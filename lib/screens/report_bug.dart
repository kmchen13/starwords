import 'package:flutter/material.dart';
import 'package:flutter_email_sender/flutter_email_sender.dart';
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

  try {
    final appLog = AppLog();
    final hasLogs = appLog.hasLogs;

    final file = hasLogs ? await appLog.getFile() : null;
    final canAttach =
        file != null && await file.exists() && await file.length() > 0;

    final subject = 'Bug StarWords v$version';
    final inlineLogs = hasLogs ? appLog.buffer.join('\n') : null;
    final bodyWithLogs =
        inlineLogs != null
            ? '$description\n\n--- Logs ---\n$inlineLogs'
            : '$description\n\n(Aucun log disponible)';

    final email = Email(
      recipients: [bugMail],
      subject: subject,
      body: canAttach ? description : bodyWithLogs,
      attachmentPaths: canAttach ? [file.path] : null,
    );

    try {
      await FlutterEmailSender.send(email);
      return; // succès
    } on PlatformException catch (e) {
      if (debug)
        AppLog().log(
          'DEBUG',
          'reportBug: FlutterEmailSender FAIL code=${e.code} '
              'message=${e.message} details=${e.details}',
        );

      // Aucune app mail capable de gérer mailto: → message clair.
      // (FlutterEmailSender lève PlatformException quand l'intent
      //  ACTION_SENDTO/mailto: ne résout vers aucune activité.)
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder:
            (ctx) => AlertDialog(
              title: const Text('Aucune application mail'),
              content: const Text(
                'Aucune application d\'envoi de mails n\'a été trouvée.\n\n'
                'Vous ne pouvez pas envoyer de rapport de bug.\n\n'
                'Installez et configurez une application mail '
                '(Gmail, Thunderbird…) puis réessayez.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('OK'),
                ),
              ],
            ),
      );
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
