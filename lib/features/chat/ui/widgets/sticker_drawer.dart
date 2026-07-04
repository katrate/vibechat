import 'package:flutter/material.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';

/// Slide-up sticker selection drawer.
class StickerDrawer extends StatefulWidget {
  const StickerDrawer({
    super.key,
    required this.onStickerSelected,
  });

  final ValueChanged<String> onStickerSelected;

  @override
  State<StickerDrawer> createState() => _StickerDrawerState();
}

class _StickerDrawerState extends State<StickerDrawer> {
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  Color _stickerColor(String name) {
    final colors = [
      AppColors.cyberPink,
      AppColors.iceCyan,
      AppColors.neonLime,
      AppColors.electricPurple,
      Colors.orangeAccent,
      Colors.greenAccent,
      Colors.lightBlueAccent,
      Colors.pinkAccent,
      Colors.redAccent,
      const Color(0xFFF59E0B),
    ];
    int hash = 0;
    for (var i = 0; i < name.length; i++) {
      hash = hash * 31 + name.codeUnitAt(i);
    }
    return colors[hash.abs() % colors.length];
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filteredStickers = kVibeStickers.where((s) => s.toLowerCase().contains(_searchQuery.toLowerCase())).toList();

    return Container(
      color: const Color(0xFF0F111E),
      height: 340,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 14, right: 14, top: 12, bottom: 8),
            child: Row(
              children: [
                const Expanded(
                  flex: 2,
                  child: Text(
                    '⚡ HIGH-VIBE STICKERS',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: Colors.grey,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _searchController,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Search...',
                      hintStyle: const TextStyle(color: Colors.white38),
                      prefixIcon: const Icon(Icons.search, color: Colors.white38, size: 16),
                      prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 16),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.05),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (val) {
                      setState(() {
                        _searchQuery = val;
                      });
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Wrap(
                spacing: 8,
                runSpacing: 10,
                children: filteredStickers.map((sticker) {
                  final color = _stickerColor(sticker);
                  return MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                    onTap: () => widget.onStickerSelected(sticker),
                    child: Container(
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: color, width: 1.5),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Text(
                        sticker,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          shadows: [Shadow(color: color, blurRadius: 4)],
                        ),
                      ),
                      ),
                    ),
                    );
                  }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

