import 'package:flutter/material.dart';
import 'package:flutter_email_sender/flutter_email_sender.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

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
    final appLog = AppLog();
    final hasLogs = appLog.hasLogs;

    final file = hasLogs ? await appLog.getFile() : null;
    final canAttach =
        file != null && await file.exists() && await file.length() > 0;

    final subject = 'Bug StarWords v$version';
    final body =
        canAttach ? description : '$description\n\n(Aucun log disponible)';

    // 1) Tentative principale : flutter_email_sender (destinataire + pièce jointe)
    final email = Email(
      recipients: [bugMail],
      subject: subject,
      body: body,
      attachmentPaths: canAttach ? [file.path] : null,
    );

    try {
      await FlutterEmailSender.send(email);
      return; // succès
    } on PlatformException catch (e) {
      debugPrint('FlutterEmailSender indisponible: ${e.code} ${e.message}');
    }

    // 2) Fallback : mailto: via url_launcher → destinataire pré-rempli.
    //    Pas de pièce jointe possible en mailto → on met les logs inline.
    final inlineLogs = hasLogs ? appLog.buffer.join('\n') : null;
    final mailtoBody =
        inlineLogs != null ? '$body\n\n--- Logs ---\n$inlineLogs' : body;

    final mailtoUri = Uri(
      scheme: 'mailto',
      path: bugMail,
      queryParameters: {'subject': subject, 'body': mailtoBody},
    );

    if (await canLaunchUrl(mailtoUri)) {
      await launchUrl(mailtoUri);
      return;
    }

    // 3) Dernier recours : partage système. Ici on NE met PAS bugMail dans
    //    le corps (share_plus ne sait pas pré-remplir un destinataire).
    //    On indique juste à l'utilisateur où envoyer.
    final shareText =
        'Bug StarWords v$version\n\n$body'
        '${inlineLogs != null ? '\n\n--- Logs ---\n$inlineLogs' : ''}';

    if (canAttach) {
      await Share.shareXFiles([XFile(file.path)], text: shareText);
    } else {
      await Share.share(shareText);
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
