import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Miniaturas para escolher qual foto do case aparece na story.
///
/// Fica sobre a WebView, então não sai na imagem compartilhada.
class StoryPhotoSelector extends StatelessWidget {
  final List<String> urls;
  final int selected;
  final ValueChanged<int> onSelected;

  const StoryPhotoSelector({
    required this.urls,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < urls.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Semantics(
              button: true,
              selected: i == selected,
              label: 'Usar foto ${i + 1} de ${urls.length} na story',
              child: GestureDetector(
                key: ValueKey('story-foto-$i'),
                onTap: () => onSelected(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: 48,
                  height: 60,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: i == selected
                        ? const Color(0xFFF5B935)
                        : Colors.white54,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: const [
                      BoxShadow(color: Colors.black45, blurRadius: 8),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: CachedNetworkImage(
                      imageUrl: urls[i],
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => const ColoredBox(
                        color: Colors.black54,
                        child: Icon(
                          Icons.image_not_supported_outlined,
                          color: Colors.white70,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
