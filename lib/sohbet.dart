import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ai.dart';
import 'ayarlar.dart';
import 'bilgi.dart';
import 'depo.dart';
import 'guncelleme.dart';
import 'kurulum.dart';

enum Durum { hazirlaniyor, kurulumGerek, hazir, hata }

const _metinUzantilari = {
  'txt', 'md', 'csv', 'json', 'xml', 'html', 'htm', 'log', 'dart', 'py', 'js',
  'ts', 'java', 'kt', 'css', 'yaml', 'yml', 'ini', 'bat', 'sh', 'sql', 'tsv',
};

class SohbetSayfasi extends StatefulWidget {
  const SohbetSayfasi({super.key});

  @override
  State<SohbetSayfasi> createState() => _SohbetSayfasiState();
}

class _SohbetSayfasiState extends State<SohbetSayfasi> {
  final _giris = TextEditingController();
  final _kaydirma = ScrollController();
  final _rec = AudioRecorder();
  final _tts = FlutterTts();
  final _resimSecici = ImagePicker();

  List<Mesaj> _mesajlar = [];
  Durum _durum = Durum.hazirlaniyor;
  String _hata = '';
  bool _mesgul = false;
  bool _kayitta = false;
  bool _sesli = false;
  int? _uzakSurum;
  Timer? _kayitZamani;
  bool _durdurIstendi = false;

  // Gönderilmeyi bekleyen ek
  Uint8List? _ekResim;
  String? _ekDosyaAdi;
  String? _ekDosyaIcerik;

  @override
  void initState() {
    super.initState();
    _baslat();
    sonSurum().then((v) {
      if (mounted) setState(() => _uzakSurum = v);
    });
  }

  @override
  void dispose() {
    _kayitZamani?.cancel();
    _giris.dispose();
    _kaydirma.dispose();
    _rec.dispose();
    _tts.stop();
    super.dispose();
  }

  Future<void> _baslat() async {
    setState(() => _durum = Durum.hazirlaniyor);
    try {
      _sesli = await Depo.sesliOku();
      _mesajlar = await Depo.mesajlariOku();
      try {
        await _tts.setLanguage('tr-TR');
        await _tts.setSpeechRate(0.5);
      } catch (_) {}
      final kurulu = await Ai.i.kuruluModel();
      if (kurulu == null) {
        if (mounted) setState(() => _durum = Durum.kurulumGerek);
        return;
      }
      await _oturumAc();
      if (mounted) setState(() => _durum = Durum.hazir);
      _asagiKaydir();
    } catch (e) {
      if (mounted) {
        setState(() {
          _durum = Durum.hata;
          _hata = '$e';
        });
      }
    }
  }

  Future<void> _kurulumAc() async {
    final sonuc = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const KurulumSayfasi()));
    if (sonuc == true) _baslat();
  }

  Future<String> _sistemMetni() async {
    final bilgi = await Depo.bilgiOku();
    final b = StringBuffer(sistemTemel);
    if (bilgi.trim().isNotEmpty) {
      b.write('\n\nKullanıcının bilgileri:\n$bilgi');
    }
    // Uygulama yeniden açıldıysa son konuşmayı kısaca hatırlat.
    final son = _mesajlar.length > 8 ? _mesajlar.sublist(_mesajlar.length - 8) : _mesajlar;
    if (son.isNotEmpty) {
      b.write('\n\nBu sohbetin son mesajları (devam ediyoruz):');
      for (final m in son) {
        var t = m.metin;
        if (t.length > 300) t = '${t.substring(0, 300)}...';
        b.write('\n${m.kullanici ? 'Kullanıcı' : 'Dartex AI'}: $t');
      }
    }
    return b.toString();
  }

  Future<void> _oturumAc() async {
    await Ai.i.yeniSohbet(await _sistemMetni());
  }

  void _asagiKaydir() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_kaydirma.hasClients) {
        _kaydirma.jumpTo(_kaydirma.position.maxScrollExtent);
      }
    });
  }

  void _soyle(String s) {
    final temiz = s.replaceAll(RegExp(r'[*#`_>|]'), ' ');
    _tts.speak(temiz);
  }

  Future<void> _yeniSohbet() async {
    await _tts.stop();
    setState(() {
      _mesajlar = [];
      _ekResim = null;
      _ekDosyaAdi = null;
      _ekDosyaIcerik = null;
    });
    await Depo.mesajlariYaz(_mesajlar);
    try {
      await _oturumAc();
    } catch (e) {
      if (mounted) {
        setState(() {
          _durum = Durum.hata;
          _hata = '$e';
        });
      }
    }
  }

  // ------------------------------------------------------------- ekler

  Future<void> _resimSec(ImageSource kaynak) async {
    try {
      final x = await _resimSecici.pickImage(
          source: kaynak, maxWidth: 1280, maxHeight: 1280, imageQuality: 85);
      if (x == null) return;
      final b = await x.readAsBytes();
      setState(() {
        _ekResim = b;
        _ekDosyaAdi = null;
        _ekDosyaIcerik = null;
      });
    } catch (e) {
      _bildir('Fotoğraf alınamadı: $e');
    }
  }

  Future<void> _dosyaSec() async {
    try {
      final r = await FilePicker.platform.pickFiles(withData: false);
      if (r == null || r.files.isEmpty) return;
      final f = r.files.first;
      final ad = f.name;
      final uz = ad.contains('.') ? ad.split('.').last.toLowerCase() : '';
      if (f.path == null) {
        _bildir('Dosya açılamadı.');
        return;
      }
      if (const {'jpg', 'jpeg', 'png', 'webp', 'bmp', 'gif'}.contains(uz)) {
        final b = await File(f.path!).readAsBytes();
        setState(() {
          _ekResim = b;
          _ekDosyaAdi = null;
          _ekDosyaIcerik = null;
        });
        return;
      }
      if (!_metinUzantilari.contains(uz)) {
        _bildir(
            'Bu dosya türünü (.$uz) henüz okuyamıyorum. PDF veya belge ise sayfasının fotoğrafını ya da ekran görüntüsünü at.');
        return;
      }
      var icerik = await File(f.path!).readAsString();
      var kesildi = false;
      if (icerik.length > 9000) {
        icerik = icerik.substring(0, 9000);
        kesildi = true;
      }
      setState(() {
        _ekResim = null;
        _ekDosyaAdi = kesildi ? '$ad (ilk 9000 harf)' : ad;
        _ekDosyaIcerik = icerik;
      });
    } catch (e) {
      _bildir('Dosya okunamadı: $e');
    }
  }

  void _ekMenusu() {
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Wrap(
          children: [
            if (!Platform.isWindows)
              ListTile(
                leading: const Icon(Icons.photo_camera),
                title: const Text('Fotoğraf çek'),
                onTap: () {
                  Navigator.pop(c);
                  _resimSec(ImageSource.camera);
                },
              ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Galeriden fotoğraf seç'),
              onTap: () {
                Navigator.pop(c);
                _resimSec(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.description),
              title: const Text('Dosya seç (txt, csv, json, kod...)'),
              onTap: () {
                Navigator.pop(c);
                _dosyaSec();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _bildir(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(s), duration: const Duration(seconds: 5)));
  }

  // ------------------------------------------------------------- mikrofon

  Future<void> _mikTikla() async {
    if (_mesgul) return;
    if (_kayitta) {
      await _kaydiBitir();
      return;
    }
    try {
      if (!await _rec.hasPermission()) {
        _bildir('Mikrofon izni gerekli. Ayarlardan Dartex AI için mikrofonu aç.');
        return;
      }
      final dir = await getTemporaryDirectory();
      final yol = '${dir.path}/ses_${DateTime.now().millisecondsSinceEpoch}.wav';
      await _rec.start(
        const RecordConfig(
            encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1),
        path: yol,
      );
      setState(() => _kayitta = true);
      _kayitZamani = Timer(const Duration(seconds: 30), () {
        if (_kayitta) _kaydiBitir();
      });
    } catch (e) {
      _bildir('Kayıt başlamadı: $e');
    }
  }

  Future<void> _kaydiBitir() async {
    _kayitZamani?.cancel();
    try {
      final yol = await _rec.stop();
      setState(() => _kayitta = false);
      if (yol == null) return;
      final bytes = await File(yol).readAsBytes();
      if (bytes.length < 4000) {
        _bildir('Ses çok kısa, tekrar dene.');
        return;
      }
      await _gonder(ses: bytes);
    } catch (e) {
      setState(() => _kayitta = false);
      _bildir('Kayıt alınamadı: $e');
    }
  }

  // ------------------------------------------------------------- gönderme

  Future<void> _gonderTikla() async {
    final metin = _giris.text.trim();
    if (metin.isEmpty && _ekResim == null && _ekDosyaIcerik == null) return;
    final resim = _ekResim;
    final dosyaAdi = _ekDosyaAdi;
    final dosyaIcerik = _ekDosyaIcerik;
    _giris.clear();
    setState(() {
      _ekResim = null;
      _ekDosyaAdi = null;
      _ekDosyaIcerik = null;
    });
    await _gonder(
        metin: metin, resim: resim, dosyaAdi: dosyaAdi, dosyaIcerik: dosyaIcerik);
  }

  Message _mesajYap({
    String metin = '',
    Uint8List? resim,
    Uint8List? ses,
    String? dosyaAdi,
    String? dosyaIcerik,
  }) {
    if (ses != null) {
      return Message.withAudio(
        text:
            'Ekteki sesli mesajı dinle. İlk satıra ne duyduğunu "Duydum: ..." diye yaz, sonra Türkçe cevap ver.',
        audioBytes: ses,
        isUser: true,
      );
    }
    if (dosyaIcerik != null) {
      final istek = metin.isEmpty ? 'Bu dosyayı oku ve kısaca özetle.' : metin;
      return Message.text(
        text: 'Dosya adı: $dosyaAdi\n--- dosya başı ---\n$dosyaIcerik\n--- dosya sonu ---\n\n$istek',
        isUser: true,
      );
    }
    if (resim != null) {
      return Message.withImages(
        text: metin.isEmpty
            ? 'Bu fotoğrafta ne var? Üstünde yazı varsa olduğu gibi oku, sonra kısaca açıkla.'
            : metin,
        imageBytes: [resim],
        isUser: true,
      );
    }
    return Message.text(text: metin, isUser: true);
  }

  Future<void> _gonder({
    String metin = '',
    Uint8List? resim,
    Uint8List? ses,
    String? dosyaAdi,
    String? dosyaIcerik,
  }) async {
    if (_mesgul || _durum != Durum.hazir) return;
    await _tts.stop();

    String? etiket;
    if (ses != null) etiket = '🎤 Sesli mesaj';
    if (dosyaAdi != null) etiket = '📄 $dosyaAdi';
    final kullaniciMesaji = Mesaj(
      true,
      ses != null ? '' : metin,
      resim: resim,
      etiket: etiket,
    );
    final cevap = Mesaj(false, '');
    setState(() {
      _mesajlar.add(kullaniciMesaji);
      _mesajlar.add(cevap);
      _mesgul = true;
      _durdurIstendi = false;
    });
    _asagiKaydir();

    final mesaj = _mesajYap(
        metin: metin, resim: resim, ses: ses, dosyaAdi: dosyaAdi, dosyaIcerik: dosyaIcerik);

    var deneme = 0;
    while (true) {
      try {
        var son = DateTime.now();
        await for (final tok in Ai.i.sor(mesaj)) {
          cevap.metin += tok;
          if (DateTime.now().difference(son).inMilliseconds > 90) {
            son = DateTime.now();
            if (mounted) setState(() {});
            _asagiKaydir();
          }
        }
        if (cevap.metin.trim().isEmpty && !_durdurIstendi) {
          cevap.metin = '(Boş cevap geldi. Tekrar dene ya da soruyu biraz değiştir.)';
        }
        break;
      } catch (e) {
        if (deneme == 0 && Ai.i.gpuKullan && cevap.metin.isEmpty) {
          // Ekran kartı çalışmadıysa işlemciyle bir kere daha dene.
          deneme++;
          try {
            await Ai.i.islemciyeGec();
            // Gönderilen mesaj bu denemeye dahil olmasın diye son mesajları çıkarıp oturumu yenile.
            final gecici = List<Mesaj>.from(_mesajlar);
            _mesajlar = gecici.sublist(0, gecici.length - 2);
            await _oturumAc();
            _mesajlar = gecici;
            continue;
          } catch (e2) {
            cevap.metin = 'Hata: $e2';
            break;
          }
        }
        cevap.metin = cevap.metin.isEmpty
            ? 'Hata oluştu: $e'
            : '${cevap.metin}\n\n(Hata oluştu: $e)';
        break;
      }
    }

    if (mounted) setState(() => _mesgul = false);
    _asagiKaydir();
    await Depo.mesajlariYaz(_mesajlar);
    if (_sesli && cevap.metin.isNotEmpty) _soyle(cevap.metin);
  }

  Future<void> _durdur() async {
    _durdurIstendi = true;
    await Ai.i.durdur();
  }

  // ------------------------------------------------------------- ekran

  Widget _baloon(Mesaj m) {
    final renk = Theme.of(context).colorScheme;
    final kul = m.kullanici;
    return Align(
      alignment: kul ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(12),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.88),
        decoration: BoxDecoration(
          color: kul ? renk.primaryContainer : renk.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (m.resim != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(m.resim!, height: 160, fit: BoxFit.cover),
                ),
              ),
            if (m.etiket != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(m.etiket!,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            if (m.metin.isNotEmpty)
              SelectableText(m.metin, style: const TextStyle(fontSize: 16, height: 1.35))
            else if (!kul)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            if (!kul && m.metin.isNotEmpty && !_mesgul)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Kopyala',
                    icon: const Icon(Icons.copy, size: 18),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: m.metin));
                      _bildir('Kopyalandı');
                    },
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Sesli oku',
                    icon: const Icon(Icons.volume_up, size: 18),
                    onPressed: () => _soyle(m.metin),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _guncellemeUyarisi() {
    final s = _uzakSurum;
    if (s == null || s <= buildNo) return const SizedBox.shrink();
    return Material(
      color: Colors.amber.shade800,
      child: InkWell(
        onTap: () =>
            launchUrl(Uri.parse(apkUrl), mode: LaunchMode.externalApplication),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.system_update, color: Colors.white),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Yeni sürüm var (sürüm $s). Güncellemek için dokun; eskisinin üstüne kurulur.',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _govde() {
    switch (_durum) {
      case Durum.hazirlaniyor:
        return const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Yapay zekâ hazırlanıyor...\nİlk açılışta biraz sürebilir.',
                  textAlign: TextAlign.center),
            ],
          ),
        );
      case Durum.kurulumGerek:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.smart_toy, size: 64),
                const SizedBox(height: 12),
                const Text(
                  'Dartex AI\'yı kullanmak için yapay zekâ dosyasını telefona indirmen gerekiyor. Bir kere iner, sonra internetsiz çalışır.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16),
                ),
                const SizedBox(height: 16),
                FilledButton(
                    onPressed: _kurulumAc, child: const Text('Yapay zekâyı indir')),
              ],
            ),
          ),
        );
      case Durum.hata:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Yapay zekâ açılamadı.',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SelectableText(_hata),
                const SizedBox(height: 12),
                Wrap(spacing: 8, children: [
                  FilledButton(onPressed: _baslat, child: const Text('Tekrar dene')),
                  OutlinedButton(
                    onPressed: () async {
                      await Ai.i.islemciyeGec();
                      _baslat();
                    },
                    child: const Text('İşlemciyle dene'),
                  ),
                ]),
              ],
            ),
          ),
        );
      case Durum.hazir:
        if (_mesajlar.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Merhaba! Yaz, konuş ya da fotoğraf at.\nTelefonun içinde çalışıyorum, internet gerekmez.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17, height: 1.4),
              ),
            ),
          );
        }
        return ListView.builder(
          controller: _kaydirma,
          padding: const EdgeInsets.all(12),
          itemCount: _mesajlar.length,
          itemBuilder: (_, i) => _baloon(_mesajlar[i]),
        );
    }
  }

  Widget _girisAlani() {
    final hazir = _durum == Durum.hazir;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_ekResim != null || _ekDosyaIcerik != null)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    if (_ekResim != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.memory(_ekResim!, height: 48, width: 48, fit: BoxFit.cover),
                      )
                    else
                      const Icon(Icons.description),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_ekResim != null
                          ? 'Fotoğraf eklendi'
                          : (_ekDosyaAdi ?? 'Dosya eklendi')),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() {
                        _ekResim = null;
                        _ekDosyaAdi = null;
                        _ekDosyaIcerik = null;
                      }),
                    ),
                  ],
                ),
              ),
            if (_kayitta)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: const [
                    Icon(Icons.fiber_manual_record, color: Colors.red, size: 16),
                    SizedBox(width: 6),
                    Text('Dinliyorum... Bitirince mikrofona tekrar dokun.'),
                  ],
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Fotoğraf / dosya ekle',
                  icon: const Icon(Icons.attach_file),
                  onPressed: hazir && !_mesgul ? _ekMenusu : null,
                ),
                Expanded(
                  child: TextField(
                    controller: _giris,
                    enabled: hazir && !_kayitta,
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.newline,
                    decoration: const InputDecoration(
                      hintText: 'Bir şey yaz...',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Konuş',
                  icon: Icon(_kayitta ? Icons.stop_circle : Icons.mic,
                      color: _kayitta ? Colors.red : null),
                  onPressed: hazir && !_mesgul ? _mikTikla : null,
                ),
                if (_mesgul)
                  IconButton.filled(
                    tooltip: 'Durdur',
                    icon: const Icon(Icons.stop),
                    onPressed: _durdur,
                  )
                else
                  IconButton.filled(
                    tooltip: 'Gönder',
                    icon: const Icon(Icons.send),
                    onPressed: hazir && !_kayitta ? _gonderTikla : null,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Dartex AI'),
            Text('sürüm $buildNo · telefonun içinde çalışır',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.normal)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Yeni sohbet',
            icon: const Icon(Icons.add_comment),
            onPressed: _mesgul ? null : _yeniSohbet,
          ),
          IconButton(
            tooltip: 'Ayarlar',
            icon: const Icon(Icons.settings),
            onPressed: () async {
              await Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => AyarlarSayfasi(
                      sesli: _sesli, sohbetiTemizle: _yeniSohbet)));
              final s = await Depo.sesliOku();
              if (mounted) setState(() => _sesli = s);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          _guncellemeUyarisi(),
          Expanded(child: _govde()),
          _girisAlani(),
        ],
      ),
    );
  }
}
