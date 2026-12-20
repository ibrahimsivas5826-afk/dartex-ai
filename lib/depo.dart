import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import 'bilgi.dart';

class Mesaj {
  Mesaj(this.kullanici, this.metin, {this.resim, this.etiket});

  final bool kullanici;
  String metin;
  final Uint8List? resim;
  final String? etiket;

  Map<String, dynamic> toJson() =>
      {'k': kullanici, 'm': metin, if (etiket != null) 'e': etiket};

  static Mesaj fromJson(Map<String, dynamic> j) => Mesaj(
        j['k'] == true,
        '${j['m'] ?? ''}',
        etiket: j['e'] as String?,
      );
}

class Depo {
  static Future<SharedPreferences> get _p => SharedPreferences.getInstance();

  static Future<String> bilgiOku() async {
    try {
      final p = await _p;
      return p.getString('bilgi') ?? varsayilanBilgi;
    } catch (_) {
      return varsayilanBilgi;
    }
  }

  static Future<void> bilgiYaz(String s) async {
    try {
      final p = await _p;
      await p.setString('bilgi', s);
    } catch (_) {}
  }

  static Future<bool> sesliOku() async {
    try {
      final p = await _p;
      return p.getBool('sesli') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> sesliYaz(bool v) async {
    try {
      final p = await _p;
      await p.setBool('sesli', v);
    } catch (_) {}
  }

  static Future<List<Mesaj>> mesajlariOku() async {
    try {
      final p = await _p;
      final s = p.getString('mesajlar');
      if (s == null) return [];
      final l = jsonDecode(s) as List<dynamic>;
      return l.map((e) => Mesaj.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> mesajlariYaz(List<Mesaj> m) async {
    try {
      final p = await _p;
      final son = m.length > 60 ? m.sublist(m.length - 60) : m;
      await p.setString('mesajlar', jsonEncode(son.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }
}
