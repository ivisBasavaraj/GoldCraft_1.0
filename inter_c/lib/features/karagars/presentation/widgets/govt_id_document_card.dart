import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../shared/widgets/gc_ui.dart';

class GovtIdDocumentCard extends StatelessWidget {
  final String url;
  const GovtIdDocumentCard({super.key, required this.url});

  @override
  Widget build(BuildContext context) {
    final resolvedUrl = AppConstants.resolveMediaUrl(url);
    final isPdf =
        Uri.tryParse(url)?.path.toLowerCase().endsWith('.pdf') ?? false;
    return Container(
      decoration: GcUi.card(radius: 18, color: GcUi.ivory),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => isPdf
            ? launchUrl(Uri.parse(resolvedUrl),
                mode: LaunchMode.externalApplication)
            : showDialog<void>(
                context: context,
                builder: (context) => Dialog(
                  backgroundColor: Colors.black,
                  insetPadding: const EdgeInsets.all(12),
                  child: Stack(
                    children: [
                      InteractiveViewer(
                        minScale: 0.5,
                        maxScale: 5,
                        child: Image.network(
                          resolvedUrl,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const SizedBox(
                            height: 300,
                            child: Center(
                              child: Text('ID image could not be loaded',
                                  style: TextStyle(color: Colors.white)),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded,
                              color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        child: SizedBox(
          height: 224,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (isPdf)
                const ColoredBox(
                  color: Colors.white,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.picture_as_pdf_rounded,
                          size: 58, color: GcUi.red),
                      SizedBox(height: 8),
                      Text('Government ID PDF',
                          style: TextStyle(
                              color: GcUi.ink, fontWeight: FontWeight.w700)),
                    ],
                  ),
                )
              else
                Image.network(
                  resolvedUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const ColoredBox(
                    color: Colors.white,
                    child: Center(child: Text('ID image could not be loaded')),
                  ),
                ),
              const Align(
                alignment: Alignment.bottomCenter,
                child: ColoredBox(
                  color: Color(0x99000000),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                    child: Row(
                      children: [
                        Icon(Icons.zoom_in_rounded,
                            size: 18, color: Colors.white),
                        SizedBox(width: 6),
                        Text('Tap to view full document',
                            style: TextStyle(color: Colors.white, fontSize: 13)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
