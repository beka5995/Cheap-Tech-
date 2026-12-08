import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../models/catalog.dart';
import 'design.dart';

class ReportDamage extends StatefulWidget {
  const ReportDamage(this.product, {super.key});
  final Product product;
  @override
  State<ReportDamage> createState() => _ReportDamageState();
}

class _ReportDamageState extends State<ReportDamage> {
  final _description = TextEditingController();
  final _files = <XFile>[];
  bool _busy = false;

  Future<void> _pick(bool camera) async {
    if (_busy || _files.length >= 5) return;
    setState(() => _busy = true);
    try {
      final picker = ImagePicker();
      final images = camera
          ? [
              await picker.pickImage(
                source: ImageSource.camera,
                maxWidth: 1600,
                imageQuality: 80,
              ),
            ].whereType<XFile>()
          : await picker.pickMultiImage(
              maxWidth: 1600,
              imageQuality: 80,
              limit: 5 - _files.length,
            );
      if (!mounted) return;
      setState(() => _files.addAll(images.take(5 - _files.length)));
    } catch (_) {
      if (mounted) toast(context, 'Could not open the camera or gallery.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share(BuildContext source) async {
    if (_busy || _files.isEmpty) return;
    final box = source.findRenderObject() as RenderBox?;
    setState(() => _busy = true);
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [..._files],
          text:
              'Product damage report\nModel: ${widget.product.title}\n${_description.text.trim()}',
          subject: 'Damage report – ${widget.product.title}',
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (mounted) {
        toast(context, 'Could not share the report from this device.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Support report')),
    body: ScrollPage(
      children: [
        Section(widget.product.title),
        TextField(
          controller: _description,
          maxLines: 4,
          maxLength: 800,
          decoration: const InputDecoration(labelText: 'Describe the damage'),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _busy || _files.length >= 5
                  ? null
                  : () => _pick(false),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Open gallery'),
            ),
            if (!kIsWeb)
              OutlinedButton.icon(
                onPressed: _busy || _files.length >= 5
                    ? null
                    : () => _pick(true),
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('Take photo'),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text('${_files.length} of 5 attachments'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final file in _files)
              SizedBox(
                width: 115,
                height: 107,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: FutureBuilder<Uint8List>(
                        future: file.readAsBytes(),
                        builder: (context, snapshot) => snapshot.hasData
                            ? Image.memory(snapshot.data!, fit: BoxFit.cover)
                            : const Center(child: Icon(Icons.image_outlined)),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      right: 0,
                      child: IconButton.filledTonal(
                        tooltip: 'Remove attachment',
                        onPressed: _busy
                            ? null
                            : () => setState(() => _files.remove(file)),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Builder(
          builder: (context) => FilledButton.icon(
            onPressed: _busy || _files.isEmpty ? null : () => _share(context),
            icon: const Icon(Icons.ios_share),
            label: const Text('Share report'),
          ),
        ),
      ],
    ),
  );
}
