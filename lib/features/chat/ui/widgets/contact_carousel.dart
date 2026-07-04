import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/models/contact_model.dart';
import '../../../../shared/widgets/vibe_avatar.dart';
import '../../../../core/services/presence_provider.dart';
import '../../../home/providers/unread_provider.dart';

/// Horizontal scrollable carousel of contacts for the chat screen.
class ContactCarousel extends ConsumerWidget {
  const ContactCarousel({
    super.key,
    required this.contacts,
    required this.selectedContact,
    required this.onSelectContact,
  });

  final List<Contact> contacts;
  final Contact selectedContact;
  final ValueChanged<Contact> onSelectContact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (contacts.isEmpty || (contacts.length == 1 && contacts.first.isPlaceholder)) {
      return const SizedBox.shrink();
    }
    
    final unreadCounts = ref.watch(unreadCountsProvider);

    return SizedBox(
      height: 70,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: contacts.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final contact = contacts[index];
          final isSelected = contact == selectedContact;
          final unreadCount = unreadCounts[contact.name] ?? 0;
          final isOnline = ref.watch(presenceProvider).contains(contact.uid);

          return MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
            onTap: () => onSelectContact(contact),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFF1E1E2F) : const Color(0xFF13141F),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? AppColors.neonLime : const Color(0xFF334155),
                  width: isSelected ? 2 : 1,
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      VibeAvatar(avatar: contact.avatar, size: 24, fontSize: 16),
                      if (unreadCount > 0)
                        Positioned(
                          right: -4,
                          top: -4,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                              color: AppColors.cyberPink,
                              shape: BoxShape.circle,
                            ),
                            constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                            child: Text(
                              unreadCount > 9 ? '9+' : '$unreadCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 8,
                                fontWeight: FontWeight.w900,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 8),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        contact.name.split(' ').first,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: isSelected ? Colors.white : Colors.grey,
                        ),
                      ),
                      if (isOnline)
                        const Text(
                          'ONLINE',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w900,
                            color: AppColors.neonLime,
                            letterSpacing: 0.5,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            ),
          );
        },
      ),
    );
  }
}

