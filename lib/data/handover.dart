import 'package:share_plus/share_plus.dart';

import '../domain/pdf_render.dart';

/// How a PDF left the app. The app never sends anything itself.
enum HandoverOutcome { shared, downloaded, dismissed, failed }

class Handover {
  const Handover(this.outcome, this.message);
  final HandoverOutcome outcome;

  /// Never claims the customer received it: the app cannot know.
  final String message;
}

/// Hands a finished PDF to the user's own apps (share sheet), or on a
/// desktop browser with no share sheet, downloads it.
Future<Handover> handOverPdf(PdfResult pdf, String fileName) async {
  final bytes = pdf.bytes;
  if (bytes == null) return Handover(HandoverOutcome.failed, pdf.problem ?? 'No PDF was made.');
  try {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile.fromData(bytes, mimeType: 'application/pdf', name: fileName)],
        fileNameOverrides: <String>[fileName],
        downloadFallbackEnabled: true,
        mailToFallbackEnabled: false,
      ),
    );
    return switch (result.status) {
      ShareResultStatus.success => Handover(HandoverOutcome.shared,
          'Handed $fileName to the app you chose. This app sends nothing itself, so check it reached the customer.'),
      ShareResultStatus.dismissed => const Handover(HandoverOutcome.dismissed, 'Nothing was shared.'),
      ShareResultStatus.unavailable => Handover(HandoverOutcome.downloaded,
          'This device has no share sheet, so $fileName was offered as a download. Check your downloads folder.'),
    };
  } on Exception catch (e) {
    return Handover(HandoverOutcome.failed, 'The PDF could not be shared or downloaded on this device ($e).');
  }
}
