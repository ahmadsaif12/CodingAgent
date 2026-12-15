class AiModelOption {
  final String modelId;
  final String provider;
  const AiModelOption({required this.modelId, required this.provider});
  String get label => '$modelId  ($provider)';
}

List<AiModelOption> parseModelOptions(dynamic data) {
  final out = <AiModelOption>[];
  final seen = <String>{};
  void add(String? model, String provider) {
    final m = (model ?? '').trim();
    if (m.isEmpty || seen.contains(m)) return;
    seen.add(m);
    out.add(AiModelOption(modelId: m, provider: provider));
  }

  if (data is Map) {
    for (final p in ((data['providers'] as List?) ?? [])) {
      if (p is Map) {
        final provider = p['provider']?.toString() ?? p['name']?.toString() ?? 'default';
        add(p['default_model']?.toString(), provider);
        final models = p['models'];
        if (models is List) {
          for (final m in models) {
            add(m.toString(), provider);
          }
        }
      }
    }
    for (final p in ((data['db_providers'] as List?) ?? [])) {
      if (p is Map) {
        final provider = p['name']?.toString() ?? 'default';
        add(p['model_name']?.toString(), provider);
        add(p['strong_model']?.toString(), provider);
      }
    }
  }
  return out;
}
