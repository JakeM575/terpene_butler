// lib/data/terpene_flavor_map.dart

class FlavorIcon {
  final String asset;
  final String label;
  const FlavorIcon(this.asset, this.label);
}

class TerpeneFlavorSpec {
  final List<FlavorIcon> icons;
  const TerpeneFlavorSpec(this.icons);
}

const _i = 'assets/icons/flavors';

/// Canonical terpene → default flavor/icon mappings.
/// Used when we only know the dominant terpene.
const Map<String, TerpeneFlavorSpec> kTerpeneFlavorMap = {
  'caryophyllene': TerpeneFlavorSpec([
    FlavorIcon('$_i/spicy.jpg', 'Spicy'),
    FlavorIcon('$_i/clove.jpg', 'Clove'),
    FlavorIcon('$_i/pepper.jpg', 'Peppery'),
  ]),
  'myrcene': TerpeneFlavorSpec([
    FlavorIcon('$_i/wood.jpg', 'Earthy'),
    FlavorIcon('$_i/pine.jpg', 'Musky'),
    FlavorIcon('$_i/herbal.jpg', 'Herbal'),
  ]),
  'limonene': TerpeneFlavorSpec([
    FlavorIcon('$_i/citrus_lemon.jpg', 'Citrus'),
    FlavorIcon('$_i/citrus_orange.jpg', 'Lemon'),
    FlavorIcon('$_i/sweet.jpg', 'Sweet'),
  ]),
  'pinene': TerpeneFlavorSpec([
    FlavorIcon('$_i/pine.jpg', 'Pine'),
    FlavorIcon('$_i/wood.jpg', 'Woody'),
    FlavorIcon('$_i/herbal.jpg', 'Fresh'),
  ]),
  'linalool': TerpeneFlavorSpec([
    FlavorIcon('$_i/lavender.jpg', 'Floral'),
    FlavorIcon('$_i/lavender.jpg', 'Lavender'),
    FlavorIcon('$_i/sweet.jpg', 'Sweet'),
  ]),
  'humulene': TerpeneFlavorSpec([
    FlavorIcon('$_i/hoppy.jpg', 'Hoppy'),
    FlavorIcon('$_i/wood.jpg', 'Woody'),
    FlavorIcon('$_i/herbal.jpg', 'Herbal'),
  ]),
  'terpinolene': TerpeneFlavorSpec([
    FlavorIcon('$_i/fruit.jpg', 'Fruity'),
    FlavorIcon('$_i/floral.jpg', 'Floral'),
    FlavorIcon('$_i/pine.jpg', 'Piney'),
  ]),
  'ocimene': TerpeneFlavorSpec([
    FlavorIcon('$_i/sweet.jpg', 'Sweet'),
    FlavorIcon('$_i/herbal.jpg', 'Herbal'),
    FlavorIcon('$_i/woody.jpg', 'Woody'),
  ]),
};

/// Default flavor spec if we can’t match anything.
const TerpeneFlavorSpec kDefaultFlavorSpec = TerpeneFlavorSpec([
  FlavorIcon('$_i/wood.jpg', 'Balanced'),
  FlavorIcon('$_i/herbal.jpg', 'Herbal'),
  FlavorIcon('$_i/sweet.jpg', 'Smooth'),
]);

/// Get terpene defaults by key.
TerpeneFlavorSpec flavorsFor(String terpene) {
  final key = terpene.toLowerCase().trim();
  return kTerpeneFlavorMap[key] ?? kDefaultFlavorSpec;
}

/// Reverse lookup: map raw flavor words (from strain data)
/// → FlavorIcon (if possible). Caller can then render icons for strain flavors.
class TerpeneFlavorMap {
  static FlavorIcon? iconFor(String key) {
    final k = key.toLowerCase().trim();

    // Citrus family
    if (k.contains('citrus') || k.contains('lemon') || k.contains('orange') || k.contains('lime')) {
      return FlavorIcon('$_i/citrus_lemon.jpg', 'Citrus');
    }

    // Pine / woody
    if (k.contains('pine')) return FlavorIcon('$_i/pine.jpg', 'Pine');
    if (k.contains('wood') || k.contains('woody')) return FlavorIcon('$_i/wood.jpg', 'Woody');

    // Floral / lavender
    if (k.contains('lavender') || k.contains('floral') || k.contains('flower')) {
      return FlavorIcon('$_i/lavender.jpg', 'Floral');
    }

    // Berries
    if (k.contains('berry') || k.contains('blueberry') || k.contains('strawberry') || k.contains('raspberry')) {
      return FlavorIcon('$_i/berry.jpg', 'Berry');
    }

    // Fuel / diesel
    if (k.contains('diesel') || k.contains('fuel') || k.contains('gas')) {
      return FlavorIcon('$_i/diesel.jpg', 'Diesel');
    }

    // Earthy / musky
    if (k.contains('earth')) return FlavorIcon('$_i/wood.jpg', 'Earthy');
    if (k.contains('musk') || k.contains('musky')) return FlavorIcon('$_i/wood.jpg', 'Musky');

    // Sweet
    if (k.contains('sweet') || k.contains('vanilla') || k.contains('candy')) {
      return FlavorIcon('$_i/sweet.jpg', 'Sweet');
    }

    // Spicy / pepper / clove
    if (k.contains('spice') || k.contains('spicy') || k.contains('pepper') || k.contains('clove')) {
      return FlavorIcon('$_i/spicy.jpg', 'Spicy');
    }

    // Herbal / fresh
    if (k.contains('herb') || k.contains('mint') || k.contains('fresh')) {
      return FlavorIcon('$_i/herbal.jpg', 'Herbal');
    }

    // Hoppy
    if (k.contains('hop') || k.contains('hoppy')) {
      return FlavorIcon('$_i/hoppy.jpg', 'Hoppy');
    }

    // Fruity
    if (k.contains('fruit') || k.contains('fruity') || k.contains('mango') || k.contains('apple') || k.contains('grape')) {
      return FlavorIcon('$_i/fruit.jpg', 'Fruity');
    }

    return null; // caller should fallback to terpene defaults
  }
}
