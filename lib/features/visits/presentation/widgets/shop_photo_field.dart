import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/app_theme.dart';

class ShopPhotoField extends StatefulWidget {
  const ShopPhotoField({
    super.key,
    required this.enabled,
    required this.onChanged,
  });

  final bool enabled;
  final ValueChanged<String?> onChanged;

  @override
  State<ShopPhotoField> createState() => _ShopPhotoFieldState();
}

class _ShopPhotoFieldState extends State<ShopPhotoField> {
  final _picker = ImagePicker();
  String? _path;
  String? _error;
  bool _picking = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) unawaited(_recoverLostPhoto());
  }

  Future<void> _recoverLostPhoto() async {
    try {
      final lost = await _picker.retrieveLostData();
      if (!mounted || !widget.enabled || _path != null || _picking) return;
      if (lost.files case [final photo, ...]) {
        _setPath(photo.path);
      }
    } catch (_) {
      // Recovery is optional. A new photo can still be selected.
    }
  }

  Future<void> _choose() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take photo'),
              onTap: () => Navigator.of(context).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.of(context).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted || !widget.enabled) return;
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final photo = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
        requestFullMetadata: false,
      );
      if (photo != null && mounted && widget.enabled) _setPath(photo.path);
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          _error = switch (error.code) {
            'camera_access_denied' || 'camera_access_restricted' => 'Camera access is unavailable. Check device settings or choose from the gallery.',
            'photo_access_denied' || 'photo_access_restricted' => 'Photo access is unavailable. Check device settings or take a photo.',
            _ => 'Couldn’t open the camera or gallery. Try again.',
          };
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Couldn’t select a photo. Try again.');
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _setPath(String? path) {
    setState(() {
      _path = path;
      _error = null;
    });
    widget.onChanged(path);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled && !_picking;
    final path = _path;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (path == null)
          OutlinedButton.icon(
            onPressed: enabled ? _choose : null,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('Add shop photo (optional)'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 48),
              side: const BorderSide(color: AppColors.border),
            ),
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  'Shop photo',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                onPressed: enabled ? () => _setPath(null) : null,
                tooltip: 'Remove photo',
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.file(
              File(path),
              height: 144,
              width: double.infinity,
              fit: BoxFit.cover,
              semanticLabel: 'Shop photo preview',
              errorBuilder: (_, _, _) =>
                  const Text('Photo preview unavailable.'),
            ),
          ),
        ],
        if (_error case final error?)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
      ],
    );
  }
}
