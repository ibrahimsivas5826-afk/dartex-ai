import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';

/// İndirilebilir yapay zekâ modeli seçeneği.
class ModelSecenegi {
  const ModelSecenegi(this.ad, this.dosya, this.url, this.boyut, this.aciklama);

  final String ad;
  final String dosya;
  final String url;
  final String boyut;
  final String aciklama;
}

const List<ModelSecenegi> modeller = [
  ModelSecenegi(
    'Hızlı model (Gemma 4 E2B)',
    'gemma-4-E2B-it.litertlm',
    'https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/resolve/main/gemma-4-E2B-it.litertlm',
    '2,6 GB',
    'Daha hızlı cevap verir, telefonu az yorar. Önerilen.',
  ),
  ModelSecenegi(
    'Güçlü model (Gemma 4 E4B)',
    'gemma-4-E4B-it.litertlm',
    'https://huggingface.co/litert-community/gemma-4-E4B-it-litert-lm/resolve/main/gemma-4-E4B-it.litertlm',
    '3,7 GB',
    'Daha akıllı cevap verir ama biraz daha yavaştır.',
  ),
];

/// Telefonun içinde çalışan yapay zekâ. İnternet ve API anahtarı gerekmez.
class Ai {
  Ai._();
  static final Ai i = Ai._();

  bool _basladi = false;
  InferenceModel? _model;
  InferenceChat? _chat;
  bool gpuKullan = true;

  Future<void> baslat() async {
    if (_basladi) return;
    await FlutterEdgeAi.initialize(inferenceEngines: const [LiteRtLmEngine()]);
    _basladi = true;
  }

  /// Telefonda kurulu model varsa onu verir.
  Future<ModelSecenegi?> kuruluModel() async {
    await baslat();
    for (final m in modeller.reversed) {
      try {
        if (await FlutterEdgeAi.isModelInstalled(m.dosya)) return m;
      } catch (_) {}
    }
    return null;
  }

  Future<void> indir(
    ModelSecenegi m,
    void Function(int yuzde) ilerleme,
    CancelToken iptal,
  ) async {
    await baslat();
    await kapat();
    await FlutterEdgeAi.installModel(
      modelType: ModelType.gemma4,
      fileType: ModelFileType.litertlm,
    )
        .fromNetwork(m.url)
        .withCancelToken(iptal)
        .withProgress(ilerleme)
        .install();
  }

  Future<void> yukle() async {
    if (_model != null) return;
    await baslat();
    _model = await FlutterEdgeAi.getActiveModel(
      maxTokens: 8192,
      preferredBackend:
          gpuKullan ? PreferredBackend.gpu : PreferredBackend.cpu,
      supportImage: true,
      supportAudio: true,
    );
  }

  /// Ekran kartıyla açılmazsa işlemciye geç.
  Future<void> islemciyeGec() async {
    gpuKullan = false;
    await kapat();
  }

  Future<void> yeniSohbet(String sistem) async {
    try {
      await _chat?.close();
    } catch (_) {}
    _chat = null;
    await yukle();
    _chat = await _model!.openChat(
      supportImage: true,
      supportAudio: true,
      systemInstruction: sistem,
    );
  }

  Stream<String> sor(Message m) async* {
    final c = _chat;
    if (c == null) throw StateError('Sohbet hazır değil');
    await c.addQueryChunk(m);
    await for (final r in c.generateChatResponseAsync()) {
      if (r is TextResponse) yield r.token;
    }
  }

  Future<void> durdur() async {
    try {
      await _chat?.stopGeneration();
    } catch (_) {}
  }

  Future<void> kapat() async {
    try {
      await _chat?.close();
    } catch (_) {}
    try {
      await _model?.close();
    } catch (_) {}
    _chat = null;
    _model = null;
  }
}
