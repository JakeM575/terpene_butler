// lib/screens/nearby_dispensaries_screen.dart
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // input formatters
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

// NEW: location + reverse geocode
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../widgets/nearby_zip_fallback_card.dart';
import '../services/analytics.dart';

// Provider-agnostic service + models
import '../services/dispensary/dispensary_service.dart';

// menu/provider links helper
import '../utils/links.dart';

enum MenuProvider { jane, dutchie, weedmaps, leafly, unknown }

class NearbyDispensariesScreen extends StatefulWidget {
  final String strainName; // passed via route arguments
  const NearbyDispensariesScreen({super.key, required this.strainName});

  @override
  State<NearbyDispensariesScreen> createState() =>
      _NearbyDispensariesScreenState();
}

class _NearbyDispensariesScreenState extends State<NearbyDispensariesScreen> {
  // --- UI state ---
  final TextEditingController _zipController = TextEditingController();
  final List<Map<String, dynamic>> _dispensaries = <Map<String, dynamic>>[];

  bool isLoading = false;
  String? _fatalError; // 'PROVIDER_DISABLED' | 'TIMEOUT' | 'GENERIC' | custom
  bool _gotIt = false;

  // Remember last searched ZIP (for "Open in Maps" CTA)
  String? _lastZip;

  // --- Provider facade ---
  late DispensaryService _svc;
  bool _svcReady = false;

  // --- One-time bootstrap guard ---
  bool _didBootstrap = false;

  @override
  void initState() {
    super.initState();
    _initSvc();
  }

  @override
  void dispose() {
    _zipController.dispose();
    super.dispose();
  }

  // ---------- Safe launch helpers ----------
  Future<bool> _safeLaunch(Uri uri,
      {LaunchMode mode = LaunchMode.externalApplication}) async {
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: mode);
      }
    } catch (_) {}
    return false;
  }

  Uri _withHttpScheme(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return Uri.parse('about:blank');
    final hasScheme =
        RegExp(r'^[a-zA-Z][a-zA-Z0-9+\-.]*://').hasMatch(trimmed);
    return Uri.parse(hasScheme ? trimmed : 'https://$trimmed');
  }

  // ---------- Service init ----------
  Future<void> _initSvc() async {
    try {
      _svc = await DispensaryService.create(); // picks provider via Remote Config
      if (!mounted) return;
      setState(() => _svcReady = true);
      await _bootstrap();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _svcReady = false;
        _fatalError = 'PROVIDER_DISABLED';
      });
    }
  }

  // ---------- Helpers ----------
  Future<void> _openMapsForZip(String zip) async {
    final q = Uri.encodeComponent('dispensary $zip');
    final uri =
        Uri.parse('https://www.google.com/maps/search/?api=1&query=$q');
    await _safeLaunch(uri);
  }

  Future<void> _openDirections(double lat, double lon,
      {String? label}) async {
    final encoded = Uri.encodeComponent(label ?? 'Destination');
    Analytics.i.directionsTapped(label ?? 'unknown');

    if (Platform.isIOS) {
      if (await _safeLaunch(Uri.parse('maps://?daddr=$lat,$lon&q=$encoded'))) {
        return;
      }
      if (await _safeLaunch(
          Uri.parse('https://maps.apple.com/?daddr=$lat,$lon&q=$encoded'))) {
        return;
      }
    }

    final geo = Uri.parse('geo:$lat,$lon?q=$lat,$lon($encoded)');
    if (await _safeLaunch(geo)) return;

    await _safeLaunch(Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$lat,$lon'));
  }

  Future<void> _openDirectionsByQuery(String name, String address) async {
    final q = Uri.encodeComponent(
        [name, address].where((s) => s.trim().isNotEmpty).join(' '));
    Analytics.i.directionsTapped(name.isEmpty ? 'unknown' : name);

    if (Platform.isIOS) {
      if (await _safeLaunch(Uri.parse('maps://?q=$q'))) return;
      if (await _safeLaunch(Uri.parse('https://maps.apple.com/?q=$q'))) return;
    }
    await _safeLaunch(
        Uri.parse('https://www.google.com/maps/search/?api=1&query=$q'));
  }

  Future<void> _callPhone(String displayPhone) async {
    final raw = displayPhone.trim();
    if (raw.isEmpty) return;

    final digits = raw.replaceAll(RegExp(r'[^0-9+]'), '');
    final normalized = digits.startsWith('+')
        ? digits
        : (digits.length == 11 && digits.startsWith('1'))
            ? '+$digits'
            : (digits.length == 10)
                ? '+1$digits'
                : digits;

    await _safeLaunch(Uri.parse('tel:$normalized'));
  }

  Future<void> _openWebsite(String url) async {
    if (url.trim().isEmpty) return;
    final uri = _withHttpScheme(url);
    await _safeLaunch(uri);
  }

  MenuProvider _detectProvider(String u) {
    final url = u.toLowerCase();
    if (url.contains('iheartjane') || url.contains('jane.app')) {
      return MenuProvider.jane;
    }
    if (url.contains('dutchie.com')) return MenuProvider.dutchie;
    if (url.contains('weedmaps.com')) return MenuProvider.weedmaps;
    if (url.contains('leafly.com')) return MenuProvider.leafly;
    return MenuProvider.unknown;
  }

  ({String? city, String? region}) _parseCityState(String addr) {
    final m = RegExp(r',\s*([A-Za-z.\s]+),\s*([A-Z]{2})\b').firstMatch(addr);
    if (m != null) {
      final city = m.group(1)?.trim();
      final region = m.group(2)?.trim();
      return (city: city?.isEmpty == true ? null : city, region: region);
    }
    return (city: null, region: null);
  }

  // ---------- Provider-agnostic fetch ----------
  Future<void> _fetchDispensaries(String zipCode) async {
    if (!_svcReady) {
      setState(() {
        _fatalError = 'PROVIDER_DISABLED';
        _dispensaries.clear();
      });
      return;
    }

    setState(() {
      isLoading = true;
      _fatalError = null;
      _dispensaries.clear();
    });

    try {
      debugPrint('[nearby] query zip=$zipCode');
      final shops = await _svc.searchNearby(location: zipCode, limit: 10);
      debugPrint('[nearby] results=${shops.length}');

      // NEW: pull any known menuUrls from Firestore
      final snap =
          await FirebaseFirestore.instance.collection('dispensaries').get();
      final byName = {
        for (final d in snap.docs)
          (d.data()['name'] as String).trim().toLowerCase(): d.data(),
      };

      if (!mounted) return;
      setState(() {
        for (final s in shops) {
          final hit = byName[s.name.trim().toLowerCase()];
          _dispensaries.add({
            'id': s.id,
            'name': s.name,
            'address': s.address,
            'lat': s.lat,
            'lon': s.lng,
            'display_phone': s.phone ?? '',
            'website': s.website ?? '',
            'menu_url': (hit?['menuUrl'] as String?) ?? '',
            'rating': null,
            'review_count': null,
            'is_closed': false,
            'distance_m': null,
          });
        }
        isLoading = false;
      });

      Analytics.i.dispensarySearch(zipCode, strain: widget.strainName);
    } catch (e) {
      debugPrint('[nearby] error: $e');
      if (!mounted) return;
      setState(() {
        isLoading = false;
        _fatalError = 'GENERIC';
      });
    }
  }

  // ---------- Use my location ----------
  Future<void> _onUseMyLocationPressed() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Turn on Location Services to use this feature.')));
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever ||
          permission == LocationPermission.denied) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Location permission denied. Enter a ZIP instead.')));
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
        timeLimit: const Duration(seconds: 6),
      );

      final placemarks =
          await placemarkFromCoordinates(pos.latitude, pos.longitude);
      final zip =
          placemarks.isNotEmpty ? (placemarks.first.postalCode ?? '').trim() : '';

      if (RegExp(r'^\d{5}$').hasMatch(zip)) {
        _zipController.text = zip;
        _lastZip = zip;

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_zip', zip);

        Analytics.i.dispensarySearch(zip, strain: widget.strainName);
        await _fetchDispensaries(zip);
      } else {
        final q = Uri.encodeComponent('dispensary');
        final url = Platform.isIOS
            ? 'https://maps.apple.com/?ll=${pos.latitude},${pos.longitude}&q=$q'
            : 'https://www.google.com/maps/search/?api=1&query=$q&query_coordinate=${pos.latitude},${pos.longitude}';
        await _safeLaunch(Uri.parse(url));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Unable to get your location right now.')));
    }
  }

  // ---------- One-time bootstrap ----------
  Future<void> _bootstrap() async {
    if (_didBootstrap) return;
    _didBootstrap = true;

    final prefs = await SharedPreferences.getInstance();
    final savedZip = prefs.getString('user_zip')?.trim();

    if (_svcReady &&
        savedZip != null &&
        RegExp(r'^\d{5}$').hasMatch(savedZip)) {
      _lastZip = savedZip;
      _zipController.text = savedZip;
      await _fetchDispensaries(savedZip);
    }
  }

  void _onSearchPressed() async {
    if (isLoading) return;
    final zip = _zipController.text.trim();

    if (RegExp(r'^\d{5}$').hasMatch(zip)) {
      _lastZip = zip;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_zip', zip);

      Analytics.i.dispensarySearch(zip, strain: widget.strainName);
      _fetchDispensaries(zip);
    } else {
      setState(() => _fatalError = 'Please enter a valid 5-digit ZIP code.');
    }
  }

  // --- MVP "I got it" helper
  Future<void> _markPurchaseDone({required String strain}) async {
    if (mounted) setState(() => _gotIt = true);

    final prefs = await SharedPreferences.getInstance();
    const key = 'purchases';
    final raw = prefs.getString(key);
    List<Map<String, dynamic>> list = [];
    if (raw != null && raw.isNotEmpty) {
      try {
        list = List<Map<String, dynamic>>.from(jsonDecode(raw));
      } catch (_) {}
    }
    list.insert(0, {'strain': strain, 'ts': DateTime.now().toIso8601String()});
    await prefs.setString(key, jsonEncode(list));

    await Analytics.i.purchaseConfirmed(strain);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Well done. The Butler has recorded your selection.'),
      behavior: SnackBarBehavior.floating,
      duration: Duration(seconds: 3),
    ));
  }

  // ---------- Card ----------
  Widget _buildDispensaryCard(Map<String, dynamic> d) {
    final name = (d['name'] as String?) ?? 'Unknown';
    final address = (d['address'] as String?) ?? '';
    final lat = d['lat'] as double?;
    final lon = d['lon'] as double?;
    final displayPhone = (d['display_phone'] as String?) ?? '';
    final website = (d['website'] as String?) ?? '';
    final menuUrl = (d['menu_url'] as String?) ?? '';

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
          // Top row: name + directions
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
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 14,
                fontFamily: 'PlayfairDisplay',
              ),
            ),
          const SizedBox(height: 10),

          const Row(
            children: [
              Text(
                'Open hours vary',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  fontFamily: 'PlayfairDisplay',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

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
                onPressed: displayPhone.trim().isEmpty
                    ? null
                    : () => _callPhone(displayPhone),
              ),
              // Website / Menu
              IconButton(
                tooltip: 'Website / Menu',
                icon: const Icon(Icons.language, color: Colors.white),
                onPressed: () async {
                  if (menuUrl.trim().isNotEmpty) {
                    Analytics.i.logEvent(
                        'menu_open', {'provider': 'direct', 'store': name});
                    await _openWebsite(menuUrl);
                    return;
                  }
                  if (website.trim().isNotEmpty) {
                    final uri = Uri.parse(
                        '${_withHttpScheme(website)}${website.contains('?') ? '&' : '?'}utm_source=terpene_butler');
                    Analytics.i
                        .logEvent('menu_open', {'provider': 'website', 'store': name});
                    await _safeLaunch(uri);
                    return;
                  }

                  final parsed = _parseCityState(address);
                  final ok = await openFirstWorking(buildMenuLinks(
                    strainName: widget.strainName,
                    storeName: name,
                    city: parsed.city,
                    region: parsed.region,
                  ));

                  if (!ok) {
                    final query = [name, address, widget.strainName, 'menu']
                        .where((s) => s.trim().isNotEmpty)
                        .join(' ');
                    final url = Uri.encodeFull(
                        'https://www.google.com/search?q=$query');
                    await _safeLaunch(Uri.parse(url));
                  }
                },
              ),
              IconButton(
                tooltip: 'Hours',
                icon: const Icon(Icons.schedule, color: Colors.white),
                onPressed: () async {
                  final q = Uri.encodeComponent('$name $address hours');
                  await _safeLaunch(
                      Uri.parse('https://www.google.com/search?q=$q'));
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bootstrap();
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFC5A253);

    if (!_svcReady || _fatalError != null) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          title: const Text('Nearby Dispensaries',
              style: TextStyle(
                  fontFamily: 'PlayfairDisplay',
                  fontSize: 20,
                  color: Color(0xFFC5A253))),
          backgroundColor: Colors.black,
          elevation: 0,
          iconTheme: const IconThemeData(color: gold),
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_fatalError is String &&
                _fatalError!.isNotEmpty &&
                _fatalError != 'PROVIDER_DISABLED')
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Text(
                  _fatalError == 'TIMEOUT'
                      ? 'Nearby search is slow right now.'
                      : (_fatalError == 'GENERIC'
                          ? 'Nearby search is unavailable.'
                          : _fatalError!),
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            const Expanded(child: NearbyZipFallbackCard()),
          ],
        ),
        floatingActionButton: _gotIt
            ? null
            : FloatingActionButton.extended(
                backgroundColor: gold,
                foregroundColor: Colors.black,
                icon: const Icon(Icons.check),
                label: const Text('I got it'),
                onPressed: () =>
                    _markPurchaseDone(strain: widget.strainName),
              ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Nearby Dispensaries',
            style: TextStyle(
                fontFamily: 'PlayfairDisplay',
                fontSize: 20,
                color: Color(0xFFC5A253))),
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: gold),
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
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(5),
                      ],
                      textInputAction: TextInputAction.search,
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
                  OutlinedButton.icon(
                    onPressed: _onUseMyLocationPressed,
                    icon: const Icon(Icons.my_location, color: gold, size: 18),
                    label: const Text('Use my location',
                        style: TextStyle(color: gold)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: gold),
                      foregroundColor: gold,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: _onSearchPressed,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: gold,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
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
            if (isLoading)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: CircularProgressIndicator(color: gold),
              ),
            Expanded(
              child: isLoading
                  ? const SizedBox.shrink()
                  : (_dispensaries.isEmpty
                      ? Center(
                          child: Padding(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'No dispensaries found for that ZIP.\nTry opening Maps?',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontFamily: 'PlayfairDisplay',
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                ElevatedButton(
                                  onPressed: () {
                                    final z = _lastZip ??
                                        _zipController.text.trim();
                                    if (z.isNotEmpty) _openMapsForZip(z);
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: gold,
                                    foregroundColor: Colors.black,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 18, vertical: 12),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(10)),
                                  ),
                                  child: const Text('Open in Maps'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _dispensaries.length,
                          itemBuilder: (context, index) =>
                              _buildDispensaryCard(_dispensaries[index]),
                        )),
            ),
          ],
        ),
      ),
      floatingActionButton: _gotIt
          ? null
          : FloatingActionButton.extended(
              backgroundColor: gold,
              foregroundColor: Colors.black,
              icon: const Icon(Icons.check),
              label: const Text('I got it'),
              onPressed: () =>
                  _markPurchaseDone(strain: widget.strainName),
            ),
    );
  }
}
