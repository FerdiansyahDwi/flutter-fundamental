import 'package:flutter/material.dart';
import 'package:pml/model/note.dart';

class NoteTile extends StatelessWidget {
  final Note note;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  const NoteTile({
    super.key,
    required this.note,
    this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isDirty = note.dirty;
    final badgeColor = isDirty ? Colors.orange : Colors.green;
    final badgeLabel = isDirty ? 'Belum tersinkron' : 'Tersinkron';

    return ListTile(
      title: Text(note.title),
      subtitle: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(top: 4),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: badgeColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: badgeColor.withValues(alpha: 0.6)),
          ),
          child: Text(
            badgeLabel,
            style: TextStyle(
              color: isDirty ? Colors.orange.shade800 : Colors.green.shade800,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      onTap: onTap,
      trailing: IconButton(
        icon: const Icon(Icons.delete_outline),
        tooltip: 'Hapus note',
        onPressed: onDelete,
      ),
    );
  }
}
