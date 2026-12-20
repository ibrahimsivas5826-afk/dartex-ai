import 'package:flutter/material.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';

import 'ai.dart';

/// Yapay zekâ modelini telefona indirme ekranı. Bir kere iner, sonra internetsiz çalışır.
class KurulumSayfasi extends StatefulWidget {
  const KurulumSayfasi({super.key});

  @override
  State<KurulumSayfasi> createState() => _KurulumSayfasiState();
}

class _KurulumSayfasiState extends State<KurulumSayfasi> {
  ModelSecenegi? _iniyor;
  int _yuzde = 0;
  String? _hata;
  CancelToken? _iptal;

  Future<void> _indir(ModelSecenegi m) async {
    final iptal = CancelToken();
    setState(() {
      _iniyor = m;
      _yuzde = 0;
      _hata = null;
      _iptal = iptal;
    });
    try {
      await Ai.i.indir(m, (p) {
        if (mounted) setState(() => _yuzde = p);
      }, iptal);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _iniyor = null;
        _hata = CancelToken.isCancel(e)
            ? 'İndirme durduruldu.'
            : 'İndirilemedi. İnternete bağlı olduğundan ve telefonda yer olduğundan emin ol, sonra tekrar dene.\n\nTeknik bilgi: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final iniyor = _iniyor != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Yapay zekâyı telefona indir')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Dartex AI telefonunun içinde çalışır. Bunun için yapay zekâ dosyasını bir kere indirmen gerekir. '
            'Sonra internet olmadan da çalışır, ücret çıkmaz, anahtar istemez.',
            style: TextStyle(fontSize: 16, height: 1.4),
          ),
          const SizedBox(height: 8),
          const Text(
            'Önemli: Wi-Fi\'ye bağlan ve indirme bitene kadar uygulamayı açık tut.',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          for (final m in modeller)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.ad,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('${m.boyut} · ${m.aciklama}'),
                    const SizedBox(height: 10),
                    if (_iniyor == m) ...[
                      LinearProgressIndicator(
                          value: _yuzde <= 0 ? null : _yuzde / 100),
                      const SizedBox(height: 6),
                      Text('İniyor: %$_yuzde'),
                      const SizedBox(height: 6),
                      OutlinedButton(
                        onPressed: () => _iptal?.cancel('Kullanıcı durdurdu'),
                        child: const Text('Durdur'),
                      ),
                    ] else
                      FilledButton(
                        onPressed: iniyor ? null : () => _indir(m),
                        child: const Text('İndir'),
                      ),
                  ],
                ),
              ),
            ),
          if (_hata != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_hata!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
      ),
    );
  }
}
