import 'package:flutter/material.dart';

import '../services/storage_url_service.dart';

/// Muestra una imagen almacenada en un bucket privado de Supabase Storage
/// resolviendo automáticamente su URL firmada temporal (`createSignedUrl`).
class SignedStorageImage extends StatefulWidget {
  const SignedStorageImage({
    super.key,
    required this.pathOrUrl,
    this.defaultBucket = 'comprobantes',
    this.expiresInSeconds = 3600,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.loadingBuilder,
    this.errorBuilder,
  });

  final String pathOrUrl;
  final String defaultBucket;
  final int expiresInSeconds;
  final double? width;
  final double? height;
  final BoxFit fit;
  final WidgetBuilder? loadingBuilder;
  final WidgetBuilder? errorBuilder;

  @override
  State<SignedStorageImage> createState() => _SignedStorageImageState();
}

class _SignedStorageImageState extends State<SignedStorageImage> {
  late Future<String> _signedUrlFuture;

  @override
  void initState() {
    super.initState();
    _signedUrlFuture = _resolveUrl();
  }

  @override
  void didUpdateWidget(covariant SignedStorageImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pathOrUrl != widget.pathOrUrl ||
        oldWidget.defaultBucket != widget.defaultBucket ||
        oldWidget.expiresInSeconds != widget.expiresInSeconds) {
      _signedUrlFuture = _resolveUrl();
    }
  }

  Future<String> _resolveUrl() {
    return StorageUrlService.getSignedUrl(
      widget.pathOrUrl,
      defaultBucket: widget.defaultBucket,
      expiresInSeconds: widget.expiresInSeconds,
    );
  }

  Widget _buildLoading(BuildContext context) {
    if (widget.loadingBuilder != null) {
      return widget.loadingBuilder!(context);
    }
    return const Padding(
      padding: EdgeInsets.all(24),
      child: Center(child: CircularProgressIndicator()),
    );
  }

  Widget _buildError(BuildContext context) {
    if (widget.errorBuilder != null) {
      return widget.errorBuilder!(context);
    }
    return const Padding(
      padding: EdgeInsets.all(24),
      child: Text('No fue posible validar el acceso al archivo.'),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _signedUrlFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildLoading(context);
        }
        final resolvedUrl = snapshot.data;
        if (snapshot.hasError || resolvedUrl == null || resolvedUrl.isEmpty) {
          return _buildError(context);
        }
        return Image.network(
          resolvedUrl,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return _buildLoading(context);
          },
          errorBuilder: (context, _, _) => _buildError(context),
        );
      },
    );
  }
}
