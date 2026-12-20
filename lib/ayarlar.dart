import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'bilgi.dart';
import 'depo.dart';
import 'guncelleme.dart';
import 'kurulum.dart';

class AyarlarSayfasi extends StatefulWidget {
  const AyarlarSayfasi({super.key, required this.sesli, required this.sohbetiTemizle});

  final bool sesli;
  final VoidCallback sohbetiTemizle;

  @override
  State<AyarlarSayfasi> createState() => _AyarlarSayfasiState();
}

class _AyarlarSayfasiState extends State<AyarlarSayfasi> {
  final _bilgi = TextEditingController();
  late bool _sesli = widget.sesli;
  bool _yuklendi = false;
  String _durum = '';

  @override
  void initState() {
    super.initState();
    Depo.bilgiOku().then((s) {
      if (!mounted) return;
      setState(() {
        _bilgi.text = s;
        _yuklendi = true;
      });
    });
  }

  @override
  void dispose() {
    _bilgi.dispose();
    super.dispose();
  }

  Future<void> _kaydet() async {
    await Depo.bilgiYaz(_bilgi.text.trim());
    await Depo.sesliYaz(_sesli);
    if (!mounted) return;
    setState(() => _durum = 'Kaydedildi. Yeni sohbette geçerli olur.');
  }

  Future<void> _guncellemeBak() async {
    setState(() => _durum = 'Bakılıyor...');
    final s = await sonSurum();
    if (!mounted) return;
    if (s == null) {
      setState(() => _durum = 'Güncelleme bilgisine ulaşılamadı (internet yok olabilir).');
    } else if (s > buildNo) {
      setState(() => _durum = 'Yeni sürüm var: sürüm $s. Aşağıdaki düğmeyle indir.');
    } else {
      setState(() => _durum = 'En son sürümdesin (sürüm $buildNo).');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        Depo.sesliYaz(_sesli);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Ayarlar')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SwitchListTile(
              value: _sesli,
              onChanged: (v) {
                setState(() => _sesli = v);
                Depo.sesliYaz(v);
              },
              title: const Text('Sesli cevap'),
              subtitle: const Text('Cevapları sesli okur (telefonun Türkçe sesiyle).'),
            ),
            const Divider(),
            const Text('Benim bilgilerim',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text(
                'Dartex AI bunları her sohbetin başında bilir. Projelerini, tercihlerini buraya yaz. Bu bilgiler sadece telefonunda durur.'),
            const SizedBox(height: 8),
            TextField(
              controller: _bilgi,
              enabled: _yuklendi,
              minLines: 8,
              maxLines: 18,
              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(onPressed: _kaydet, child: const Text('Kaydet')),
                OutlinedButton(
                  onPressed: () => setState(() => _bilgi.text = varsayilanBilgi),
                  child: const Text('Başlangıç metnine dön'),
                ),
              ],
            ),
            if (_durum.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_durum),
              ),
            const Divider(height: 32),
            ListTile(
              leading: const Icon(Icons.download),
              title: const Text('Yapay zekâ modelini değiştir / yeniden indir'),
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<bool>(builder: (_) => const KurulumSayfasi())),
            ),
            ListTile(
              leading: const Icon(Icons.delete_sweep),
              title: const Text('Sohbeti temizle'),
              onTap: () {
                widget.sohbetiTemizle();
                Navigator.of(context).pop();
              },
            ),
            const Divider(height: 32),
            Text('Dartex AI · sürüm $buildNo'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                    onPressed: _guncellemeBak,
                    child: const Text('Güncelleme var mı?')),
                FilledButton(
                  onPressed: () =>
                      launchUrl(Uri.parse(apkUrl), mode: LaunchMode.externalApplication),
                  child: const Text('Son sürümü indir'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
