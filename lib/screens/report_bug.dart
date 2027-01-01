import 'package:flutter/material.dart';
import 'package:flutter_email_sender/flutter_email_sender.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart';

import 'package:starwords/services/app_log.dart';
import 'package:starwords/services/utility.dart';
import 'package:starwords/constants.dart';

/// Ouvre la fenêtre de saisie puis prépare le mail avec les logs joints.
Future<void> reportBug(BuildContext context) async {
  final description = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _BugReportDialog(),
  );
  if (description == null || !context.mounted) return; // annulé

  final messenger = ScaffoldMessenger.of(context);
  try {
    final file = await AppLog().getFile();
    final hasLogs = file != null && await file.exists();
    final body =
        hasLogs ? description : '$description\n\n(Aucun log disponible)';

    final email = Email(
      recipients: [bugMail],
      subject: 'Bug StarWords v$version',
      body: body,
      attachmentPaths: hasLogs ? [file.path] : null,
    );

    try {
      await FlutterEmailSender.send(email);
    } on PlatformException catch (e) {
      // Pas de messagerie capable de joindre un fichier (ou aucune app mail) :
      // on retombe sur un partage classique.
      debugPrint('FlutterEmailSender indisponible: ${e.code} ${e.message}');
      final text = 'À envoyer à $bugMail\n\n$body';
      if (hasLogs) {
        await Share.shareXFiles([XFile(file.path)], text: text);
      } else {
        await Share.share(text);
      }
    }
  } catch (e) {
    showSnackBarOk(context, 'Envoi impossible. Écrivez à $bugMail ($e)');
  }
}

class _BugReportDialog extends StatefulWidget {
  const _BugReportDialog();

  @override
  State<_BugReportDialog> createState() => _BugReportDialogState();
}

class _BugReportDialogState extends State<_BugReportDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Décrivez le bug'),
      content: SizedBox(
        width: double.maxFinite,
        child: TextField(
          controller: _controller,
          autofocus: true,
          minLines: 5,
          maxLines: 8,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Que s’est-il passé ?',
            border: OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        // Actif seulement quand du texte a été saisi.
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder:
              (context, value, _) => FilledButton(
                onPressed:
                    value.text.trim().isEmpty
                        ? null
                        : () => Navigator.pop(context, value.text.trim()),
                child: const Text('Envoyer'),
              ),
        ),
      ],
    );
  }
}
