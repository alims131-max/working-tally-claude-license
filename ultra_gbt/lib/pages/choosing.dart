import 'package:material_ui/material_ui.dart';

import '../device/picking.dart';
import '../look/neon.dart';
import '../models.dart';
import 'scope.dart';

enum FileChoice {
  camera(Icons.photo_camera_rounded, 'Take a photo'),
  gallery(Icons.photo_library_rounded, 'Choose a photo'),
  pdf(Icons.picture_as_pdf_rounded, 'Choose a PDF');

  const FileChoice(this.icon, this.label);

  final IconData icon;
  final String label;
}

/// Lets the person add a photo or PDF. When [among] leaves more than one way to
/// do that on this device, it asks which.
Future<ChosenFile?> chooseFile(
  BuildContext context, {
  List<FileChoice> among = FileChoice.values,
}) async {
  final picking = context.picking;
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  final choices = [
    for (final choice in among)
      if (choice != FileChoice.camera || picking.hasCamera) choice,
  ];
  final choice = choices.length == 1
      ? choices.single
      : await showModalBottomSheet<FileChoice>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (context) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final choice in choices)
                    ListTile(
                      leading: Icon(choice.icon, color: Neon.orchid),
                      title: Text(choice.label),
                      onTap: () => Navigator.of(context).pop(choice),
                    ),
                ],
              ),
            ),
          ),
        );
  try {
    return switch (choice) {
      FileChoice.camera => await picking.photo(fromCamera: true),
      FileChoice.gallery => await picking.photo(fromCamera: false),
      FileChoice.pdf => await picking.pdf(),
      null => null,
    };
  } on FileRefused catch (refused) {
    if (context.mounted) showNote(context, refused.message);
  } on Object catch (error) {
    debugPrint('Could not open the file: $error');
    if (context.mounted) showNote(context, 'I can’t open that file.');
  }
  return null;
}
