// lib/screens/nearby_dispensaries_screen.dart
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

// analytics helper
import '../services/analytics.dart';

/// Supported menu providers (for deep links / formatting)
enum MenuProvider { jane, dutchie, weedmaps, leafly, unknown }

class NearbyDispensariesScreen extends StatefulWidget {
  final String strainName;

  const NearbyDispensariesScreen({super.key, required this.strainName});

  @override
  State<NearbyDispensariesScreen> createState() =>
      _NearbyDispensariesScreenState();
}

class _NearbyDispensariesScreenState extends State<NearbyDispensariesScreen> {
  final TextEditingController _zipController = TextEditingController();
  final Map<String, Map<String, dynamic>> _detailsCache = {}; // id -> details
  List<Map<String, dynamic>> _dispensaries = [];
  bool isLoading = false;
  String? _error;

  // ---- Config ----
  // TODO: Move this key server-side (Cloud Function proxy) before public beta
  static const String _yelpApiKey =
      'FbIZGew9TC2KXUR--7MbAv-8f6TUnF-Za-P6VDSorFGpuJQewjxSx_fiYrpv2m3HA37xM1MGpmES1ZHoRxm7fNZ0vBTIuooAdX0TlHgYM0ncGLHixFMIoENf80yKaHYx';

  @override
  void dispose() {
    _zipController.dispose();
    super.dispose();
  }

  // ---- Distance helper ----
  String _formatDistance(num? meters, {bool metric = false}) {
    if (meters == null) return '';
    if (metric) {
      final km = meters / 1000.0;
      return km < 1 ? '${meters.toStringAsFixed(0)} m' : '${km.toStringAsFixed(1)} km';
    } else {
      final miles = meters * 0.000621371;
      return '${miles.toStringAsFixed(miles < 10 ? 1 : 0)} mi';
    }
  }

  // ---- Time formatting (HHmm -> h:mm AM/PM) ----
  String _formatHHmm(String hhmm) {
    if (hhmm.length != 4) return hhmm;
    final h = int.tryParse(hhmm.substring(0, 2)) ?? 0;
    final m = int.tryParse(hhmm.substring(2)) ?? 0;
    final period = h >= 12 ? 'PM' : 'AM';
    final h12 = (h % 12 == 0) ? 12 : (h % 12);
    return '$h12:${m.toString().padLeft(2, '0')} $period';
  }

  // ---- Maps / Calls / Websites ----
  Future<void> _openDirections(double lat, double lon, {String? label}) async {
    final encoded = Uri.encodeComponent(label ?? 'Destination');
    Analytics.i.directionsTapped(label ?? 'unknown');

    if (Platform.isIOS) {
      final apple = Uri.parse('maps://?daddr=$lat,$lon&q=$encoded');
      if (await canLaunchUrl(apple)) {
        await launchUrl(apple, mode: LaunchMode.externalApplication);
        return;
      }
      await launchUrl(
        Uri.parse('https://maps.apple.com/?daddr=$lat,$lon&q=$encoded'),
        mode: LaunchMode.externalApplication,
      );
      return;
    }

    final geo = Uri.parse('geo:$lat,$lon?q=$lat,$lon($encoded)');
    if (await canLaunchUrl(geo)) {
      await launchUrl(geo, mode: LaunchMode.externalApplication);
      return;
    }

    final web = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lon');
    await launchUrl(web, mode: LaunchMode.externalApplication);
  }

  Future<void> _openDirectionsByQuery(String name, String address) async {
    final q = Uri.encodeComponent([name, address].where((s) => s.trim().isNotEmpty).join(' '));
    Analytics.i.directionsTapped(name.isEmpty ? 'unknown' : name);

    if (Platform.isIOS) {
      final apple = Uri.parse('maps://?q=$q');
      if (await canLaunchUrl(apple)) {
        await launchUrl(apple, mode: LaunchMode.externalApplication);
        return;
      }
      final appleWeb = Uri.parse('https://maps.apple.com/?q=$q');
      if (await canLaunchUrl(appleWeb)) {
        await launchUrl(appleWeb, mode: LaunchMode.externalApplication);
        return;
      }
    }

    final gmapsWeb = Uri.parse('https://www.google.com/maps/search/?api=1&query=$q');
    await launchUrl(gmapsWeb, mode: LaunchMode.externalApplication);
  }

  Future<void> _callPhone(String displayPhone) async {
    if (displayPhone.trim().isEmpty) return;
    // Keep leading + only if at start; strip everything else
    final normalized = displayPhone.replaceAll(RegExp(r'(?<!^)\+|[^0-9+]'), '');
    final uri = Uri.parse('tel:$normalized');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _openWebsite(String url) async {
    if (url.trim().isEmpty) return;
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  // ---- Yelp fetch (list) ----
  Future<void> _fetchDispensaries(String zipCode) async {
    setState(() {
      isLoading = true;
      _error = null;
      _dispensaries.clear();
      _detailsCache.clear();
    });

    final query = '${widget.strainName} dispensary';
    final url = Uri.https('api.yelp.com', '/v3/businesses/search', {
      'term': query,
      'categories': 'cannabisdispensaries',
      'location': zipCode,
      'limit': '10',
      'sort_by': 'distance',
    });

    try {
      final resp = await http
          .get(url, headers: {'Authorization': 'Bearer $_yelpApiKey'})
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;

      if (resp.statusCode != 200) {
        throw Exception('HTTP ${resp.statusCode}: ${resp.body}');
      }

      final decoded = json.decode(resp.body) as Map<String, dynamic>;
      final businesses = (decoded['businesses'] as List?) ?? const [];

      setState(() {
        _dispensaries = businesses.map<Map<String, dynamic>>((raw) {
          final b = (raw as Map).cast<String, dynamic>();
          final location = (b['location'] as Map?)?.cast<String, dynamic>() ?? const {};
          final coords = (b['coordinates'] as Map?)?.cast<String, dynamic>() ?? const {};
          final addressLines = (location['display_address'] as List?)
                  ?.map((e) => e.toString())
                  .toList() ??
              const <String>[];

          return {
            'id': b['id']?.toString() ?? '',
            'name': b['name']?.toString() ?? 'Unknown',
            'rating': (b['rating'] as num?)?.toDouble(),
            'review_count': (b['review_count'] as num?)?.toInt(),
            'is_closed': (b['is_closed'] as bool?) ?? false,
            'address': addressLines.join(', '),
            'distance_m': (b['distance'] as num?)?.toDouble(),
            'lat': (coords['latitude'] as num?)?.toDouble(),
            'lon': (coords['longitude'] as num?)?.toDouble(),
            // Actions
            'yelp_url': b['url']?.toString() ?? '',
            'display_phone': b['display_phone']?.toString() ?? '',
          };
        }).toList();
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
        _error = e.toString().contains('TimeoutException')
            ? 'Yelp is taking too long. Try again.'
            : 'Yelp lookup failed. ${e.toString()}';
      });
    }
  }

  // ---- Yelp details (hours, official extras) ----
  Future<Map<String, dynamic>?> _fetchBusinessDetails(String id) async {
    if (id.isEmpty) return null;
    if (_detailsCache.containsKey(id)) return _detailsCache[id];

    final url = Uri.https('api.yelp.com', '/v3/businesses/$id');
    try {
      final resp = await http
          .get(url, headers: {'Authorization': 'Bearer $_yelpApiKey'})
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode != 200) {
        return null;
      }
      final decoded = json.decode(resp.body) as Map<String, dynamic>;
      _detailsCache[id] = decoded;
      return decoded;
    } catch (_) {
      return null;
    }
  }

  // ---- Build weekly hours text from Yelp details ----
  List<String> _buildWeeklyHours(Map<String, dynamic> details) {
    // Yelp: hours[0].open[{ day:0..6 (Mon..Sun), start:'HHmm', end:'HHmm', is_overnight:bool }]
    final hours = (details['hours'] as List?)?.cast<Map<String, dynamic>>();
    if (hours == null || hours.isEmpty) return const [];

    final open = (hours[0]['open'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final Map<int, List<String>> dayToRanges = {for (var d = 0; d < 7; d++) d: []};

    for (final o in open) {
      final day = (o['day'] as num?)?.toInt() ?? 0; // 0=Mon
      final start = (o['start'] as String?) ?? '';
      final end = (o['end'] as String?) ?? '';
      final isOvernight = (o['is_overnight'] as bool?) ?? false;

      final label = isOvernight
          ? '${_formatHHmm(start)} – ${_formatHHmm(end)} (overnight)'
          : '${_formatHHmm(start)} – ${_formatHHmm(end)}';
      dayToRanges[day]!.add(label);
    }

    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return List<String>.generate(7, (i) {
      final ranges = dayToRanges[i]!;
      return '${days[i]}: ${ranges.isEmpty ? 'Closed' : ranges.join(', ')}';
    });
  }

  // ---- Today closing time helper ----
  String? _todayClosingTime(Map<String, dynamic> details) {
    final hoursList = (details['hours'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    if (hoursList.isEmpty) return null;

    final openTimes = (hoursList[0]['open'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    if (openTimes.isEmpty) return null;

    // Yelp: 0=Mon ... 6=Sun ; Dart: 1=Mon ... 7=Sun
    final now = DateTime.now();
    final todayIndex = now.weekday - 1; // 0..6
    final todays = openTimes.where((o) => (o['day'] as num?)?.toInt() == todayIndex).toList();
    if (todays.isEmpty) return null;

    final end = todays.last['end'] as String?;
    if (end == null || end.length != 4) return null;
    return _formatHHmm(end);
  }

  // ---- Menu provider detection & deep-link flow ----
  MenuProvider _detectProvider(String u) {
    final url = u.toLowerCase();
    if (url.contains('iheartjane') || url.contains('jane.app')) return MenuProvider.jane;
    if (url.contains('dutchie.com')) return MenuProvider.dutchie;
    if (url.contains('weedmaps.com')) return MenuProvider.weedmaps;
    if (url.contains('leafly.com')) return MenuProvider.leafly;
    return MenuProvider.unknown;
  }

  Future<void> _openMenu({
    required String id,
    required String name,
    required String address,
    required String fallbackYelpUrl,
  }) async {
    // 1) Try Yelp details for official website
    final details = await _fetchBusinessDetails(id);
    String website = (details?['url_overrides']?['website'] as String?) ??
        (details?['url'] as String?) ??
        '';

    website = (website).trim();

    if (website.isNotEmpty) {
      final provider = _detectProvider(website);

      // For v1 we still open the website, but keep hooks for future deep links.
      switch (provider) {
        case MenuProvider.jane:
        case MenuProvider.dutchie:
        case MenuProvider.weedmaps:
        case MenuProvider.leafly:
          await _openWebsite('$website${website.contains('?') ? '&' : '?'}utm_source=terpene_butler');
          return;
        case MenuProvider.unknown:
          await _openWebsite(website);
          return;
      }
    }

    // 2) If no official website from Yelp details, use a targeted Google search.
    final query = [name, address, 'menu'].where((s) => s.trim().isNotEmpty).join(' ');
    final searchUrl = Uri.encodeFull('https://www.google.com/search?q=$query');
    await launchUrl(Uri.parse(searchUrl), mode: LaunchMode.externalApplication);
  }

  // ---- UI actions ----
  void _onSearchPressed() {
    if (isLoading) return; // debounce
    final zip = _zipController.text.trim();
    if (RegExp(r'^\d{5}$').hasMatch(zip)) {
      Analytics.i.dispensarySearch(zip, strain: widget.strainName); // analytics
      _fetchDispensaries(zip);
    } else {
      setState(() => _error = 'Please enter a valid 5-digit ZIP code.');
    }
  }

  Future<void> _showHoursSheet(String id, String name) async {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.black,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return FutureBuilder<Map<String, dynamic>?>(
          future: _fetchBusinessDetails(id),
          builder: (ctx, snap) {
            final gold = const Color(0xFFC5A253);
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator(color: Color(0xFFC5A253))),
              );
            }
            final details = snap.data;
            final weekly = details == null ? const <String>[] : _buildWeeklyHours(details);

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$name • Hours',
                    style: TextStyle(
                      fontFamily: 'PlayfairDisplay',
                      fontSize: 18,
                      color: gold,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (weekly.isEmpty)
                    const Text('Hours not available.',
                        style: TextStyle(color: Colors.white70))
                  else
                    ...weekly.map((line) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(line,
                              style: const TextStyle(color: Colors.white70, fontSize: 14)),
                        )),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDispensaryCard(Map<String, dynamic> d) {
    final id = d['id'] as String? ?? '';
    final name = d['name'] as String? ?? 'Unknown';
    final address = d['address'] as String? ?? '';
    final rating = d['rating'] as double?;
    final reviews = d['review_count'] as int?;
    final isClosed = (d['is_closed'] as bool?) ?? false;
    final distance = _formatDistance(d['distance_m'] as num?);
    final lat = d['lat'] as double?;
    final lon = d['lon'] as double?;
    final yelpUrl = d['yelp_url'] as String? ?? '';
    final displayPhone = d['display_phone'] as String? ?? '';

    final ratingText = rating != null ? '${rating.toStringAsFixed(1)} ★' : '—';
    final reviewsText = reviews != null ? ' ($reviews)' : '';
    final canRoute = (lat != null && lon != null) || address.isNotEmpty;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.grey.shade900,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFC5A253).withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row: name + distance + directions
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontFamily: 'PlayfairDisplay',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFC5A253),
                  ),
                ),
              ),
              if (distance.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    distance,
                    style: const TextStyle(color: Colors.white70, fontSize: 13, fontFamily: 'PlayfairDisplay'),
                  ),
                ),
              if (canRoute)
                TextButton(
                  onPressed: () {
                    if (lat != null && lon != null) {
                      _openDirections(lat, lon, label: name);
                    } else {
                      _openDirectionsByQuery(name, address);
                    }
                  },
                  child: const Text('Directions'),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (address.isNotEmpty)
            Text(
              address,
              style: const TextStyle(color: Colors.white70, fontSize: 14, fontFamily: 'PlayfairDisplay'),
            ),
          const SizedBox(height: 6),

          // Ratings + status (inline closing time)
          Row(
            children: [
              Text(
                '$ratingText$reviewsText',
                style: const TextStyle(color: Colors.white70, fontSize: 13, fontFamily: 'PlayfairDisplay'),
              ),
              const SizedBox(width: 10),
              FutureBuilder<Map<String, dynamic>?>(
                future: _fetchBusinessDetails(id),
                builder: (context, snapshot) {
                  bool closedNow = isClosed;
                  String label = closedNow ? 'Closed' : 'Open Now';

                  if (!closedNow && snapshot.hasData && snapshot.data != null) {
                    final closing = _todayClosingTime(snapshot.data!);
                    if (closing != null) {
                      label = 'Open • closes $closing';
                    }
                  }

                  return Text(
                    label,
                    style: TextStyle(
                      color: closedNow ? Colors.redAccent : Colors.greenAccent,
                      fontSize: 13,
                      fontFamily: 'PlayfairDisplay',
                    ),
                  );
                },
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Butler actions: Directions / Call / Website / Hours
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                tooltip: 'Directions',
                icon: const Icon(Icons.map, color: Colors.white),
                onPressed: () {
                  if (lat != null && lon != null) {
                    _openDirections(lat, lon, label: name);
                  } else {
                    _openDirectionsByQuery(name, address);
                  }
                },
              ),
              IconButton(
                tooltip: 'Call',
                icon: const Icon(Icons.phone, color: Colors.white),
                onPressed: displayPhone.trim().isEmpty ? null : () => _callPhone(displayPhone),
              ),
              IconButton(
                tooltip: 'Website / Menu',
                icon: const Icon(Icons.language, color: Colors.white),
                onPressed: id.isEmpty
                    ? null
                    : () => _openMenu(
                          id: id,
                          name: name,
                          address: address,
                          fallbackYelpUrl: yelpUrl,
                        ),
              ),
              IconButton(
                tooltip: 'Hours',
                icon: const Icon(Icons.schedule, color: Colors.white),
                onPressed: id.isEmpty ? null : () => _showHoursSheet(id, name),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---- UI ----
  @override
  Widget build(BuildContext context) {
    final gold = const Color(0xFFC5A253);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text(
          'Nearby Dispensaries',
          style: TextStyle(
            fontFamily: 'PlayfairDisplay',
            fontSize: 20,
            color: Color(0xFFC5A253),
          ),
        ),
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: IconThemeData(color: gold),
      ),
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/monogram_leaf_only_dark.png'),
            fit: BoxFit.cover,
            opacity: 0.34,
          ),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _zipController,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Enter ZIP Code',
                        hintStyle: const TextStyle(color: Colors.white54),
                        filled: true,
                        fillColor: Colors.grey.shade900,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade800),
                        ),
                      ),
                      onSubmitted: (_) => _onSearchPressed(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: _onSearchPressed,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: gold,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text(
                      'Search',
                      style: TextStyle(
                        fontFamily: 'PlayfairDisplay',
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(_error!, style: const TextStyle(color: Colors.redAccent)),
              ),
            if (isLoading)
              const Padding(
                padding: EdgeInsets.only(top: 20),
                child: CircularProgressIndicator(color: Color(0xFFC5A253)),
              ),
            Expanded(
              child: ListView.builder(
                itemCount: _dispensaries.length,
                itemBuilder: (context, index) => _buildDispensaryCard(_dispensaries[index]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
