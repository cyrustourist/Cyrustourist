import 'dart:convert';

import 'safe_prefs.dart';

import '../map_place.dart';

/// ذخیره‌سازی علاقه‌مندی‌های نقشه.
///
/// این سرویس مستقل از FavoritesService قدیمی است
/// چون MapPlace مدل متفاوتی دارد.
class MapPlaceFavoritesService {
  static const _storageKey = 'cyrus_map_place_favorites';

  Future<List<MapPlace>> loadFavorites() async {
    final pref = await SharedPreferences.getInstance();

    final raw = pref.getStringList(_storageKey) ?? [];

    return raw
        .map(_decode)
        .whereType<MapPlace>()
        .toList();
  }

  Future<Set<String>> loadFavoriteIds() async {
    final favorites = await loadFavorites();

    return favorites.map((place) => place.id).toSet();
  }

  Future<bool> isFavorite(String placeId) async {
    final ids = await loadFavoriteIds();

    return ids.contains(placeId);
  }

  /// اضافه یا حذف یک مکان از علاقه‌مندی‌ها
  Future<bool> toggleFavorite(MapPlace place) async {
    final pref = await SharedPreferences.getInstance();

    final raw = pref.getStringList(_storageKey) ?? [];

    final list = raw
        .map(_decode)
        .whereType<MapPlace>()
        .toList();

    final exists = list.any(
      (item) => item.id == place.id,
    );

    if (exists) {
      list.removeWhere(
        (item) => item.id == place.id,
      );
    } else {
      list.add(
        place.copyWith(isFavorite: true),
      );
    }

    await pref.setStringList(
      _storageKey,
      list
          .map(
            (item) => jsonEncode(item.toJson()),
          )
          .toList(),
    );

    return !exists;
  }

  /// ادغام مکان‌های دریافتی از گوشی دیگر (فقط مکان‌هایی که از قبل نیستند). خروجی: تعداد افزوده‌شده
  Future<int> mergeFromJson(List<dynamic> incoming) async {
    final pref = await SharedPreferences.getInstance();
    final list = (pref.getStringList(_storageKey) ?? <String>[]).map(_decode).whereType<MapPlace>().toList();
    final ids = list.map((p) => p.id).toSet();
    var added = 0;
    for (final j in incoming) {
      try {
        final place = MapPlace.fromJson(Map<String, dynamic>.from(j as Map));
        if (place.id.isEmpty || ids.contains(place.id)) continue;
        ids.add(place.id);
        list.add(place.copyWith(isFavorite: true));
        added++;
      } catch (_) {}
    }
    if (added > 0) {
      await pref.setStringList(_storageKey, list.map((item) => jsonEncode(item.toJson())).toList());
    }
    return added;
  }

  MapPlace? _decode(String raw) {
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return MapPlace.fromJson(json);
    } catch (_) {
      return null;
    }
  }
}
