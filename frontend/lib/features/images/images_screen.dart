import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/media_url.dart';
import '../../models/uploaded_image.dart';
import '../../providers/chat_provider.dart';
import '../../services/api_client.dart';

class ImagesScreen extends ConsumerStatefulWidget {
  const ImagesScreen({super.key});

  @override
  ConsumerState<ImagesScreen> createState() => _ImagesScreenState();
}

class _ImagesScreenState extends ConsumerState<ImagesScreen> {
  List<UploadedImage>? _images;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final images = await ref.read(chatProvider.notifier).fetchImages();
      if (mounted) setState(() => _images = images);
    } catch (e) {
      if (mounted) setState(() => _error = extractErrorMessage(e));
    }
  }

  Future<void> _askDialog(UploadedImage image) async {
    final controller = TextEditingController();
    var busy = false;
    String? answer;
    String? error;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(image.originalName.isEmpty ? 'Image' : image.originalName),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(resolveMediaUrl(image.imageUrl), height: 220, fit: BoxFit.cover),
                  ),
                  if (image.description.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(image.description),
                  ],
                  if (image.ocrText.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text('OCR: ${image.ocrText}', style: Theme.of(ctx).textTheme.bodySmall),
                  ],
                  const SizedBox(height: 16),
                  TextField(
                    controller: controller,
                    decoration: const InputDecoration(labelText: 'Ask about this picture'),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 10),
                    Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                  ],
                  if (answer != null) ...[
                    const SizedBox(height: 12),
                    Text(answer!, style: Theme.of(ctx).textTheme.bodyMedium),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      final q = controller.text.trim();
                      if (q.isEmpty) return;
                      setDialogState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        final result = await ref.read(chatProvider.notifier).askAboutImage(image.id, q);
                        setDialogState(() => answer = result.assistantMessage.content);
                      } catch (e) {
                        setDialogState(() => error = extractErrorMessage(e));
                      } finally {
                        setDialogState(() => busy = false);
                      }
                    },
              child: busy ? const Text('Asking…') : const Text('Ask'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
  }

  Future<void> _delete(UploadedImage image) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete image?'),
        content: Text('“${image.originalName}” will be removed from your image knowledge base.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(chatProvider.notifier).deleteImage(image.id);
      if (mounted) setState(() => _images = _images?.where((i) => i.id != image.id).toList());
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final images = _images;
    return Scaffold(
      appBar: AppBar(title: const Text('My Images')),
      body: _error != null
          ? Center(child: Text(_error!))
          : images == null
              ? const Center(child: CircularProgressIndicator())
              : images.isEmpty
                  ? const Center(child: Text('No uploaded images yet.\nAttach an image in chat to ask about it.'))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: GridView.builder(
                        padding: const EdgeInsets.all(12),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 0.85,
                        ),
                        itemCount: images.length,
                        itemBuilder: (context, i) {
                          final img = images[i];
                          return Card(
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => _askDialog(img),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: Image.network(
                                      resolveMediaUrl(img.imageUrl),
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const Center(child: Icon(Icons.broken_image_outlined)),
                                    ),
                                  ),
                                  ListTile(
                                    dense: true,
                                    title: Text(img.originalName, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    subtitle: Text(img.description, maxLines: 2, overflow: TextOverflow.ellipsis),
                                    trailing: IconButton(
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: () => _delete(img),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
