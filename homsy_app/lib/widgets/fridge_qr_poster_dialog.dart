import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:qr_flutter/qr_flutter.dart';
import '../services/rotation_service.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../utils/pdf_file_helper.dart';
import '../utils/whatsapp_helper.dart';

Future<void> showFridgeQrPosterDialog(BuildContext context, StorageService storage) async {
  final settings = storage.getSettings();
  final members = storage.getMembers();
  final now = DateTime.now();
  final duties = RotationService.getDutiesForDate(now, members);
  final b1 = duties.bathroom1Cleaner ?? RotationService.getWeeklyBathroomCleaner(1, now, members);
  final b2 = duties.bathroom2Cleaner ?? RotationService.getWeeklyBathroomCleaner(2, now, members);
  final r1 = duties.room1Cleaner ?? RotationService.getWeeklyRoomCleaner(1, now, members);
  final r2 = duties.room2Cleaner ?? RotationService.getWeeklyRoomCleaner(2, now, members);
  final r3 = duties.room3Cleaner ?? RotationService.getWeeklyRoomCleaner(3, now, members);

  final roomCode = settings.cloudAccommodationCode.isNotEmpty ? settings.cloudAccommodationCode : 'MAXWIN-104';
  final dutiesQrPayload = 'https://maxwin104.netlify.app/?code=$roomCode&tab=chores';
  final shoppingQrPayload = 'https://maxwin104.netlify.app/?code=$roomCode&tab=shopping';
  final isDark = AppTheme.isDark(context);
  final messenger = ScaffoldMessenger.maybeOf(context);

  Future<void> exportPosterPdf() async {
    try {
      final pdf = pw.Document();
      final bold = pw.Font.helveticaBold();
      final regular = pw.Font.helvetica();

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(28),
          build: (pw.Context ctx) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text('MAXWIN 104 ACCOMMODATION', style: pw.TextStyle(font: bold, fontSize: 22)),
                pw.SizedBox(height: 4),
                pw.Text(
                  'FRIDGE QUICK-SCAN POSTER • Code: $roomCode',
                  style: pw.TextStyle(font: regular, fontSize: 12, color: PdfColors.grey700),
                ),
                pw.SizedBox(height: 16),
                pw.Divider(),
                pw.SizedBox(height: 12),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
                  children: [
                    pw.Column(
                      children: [
                        pw.Text("Check Today's Duties", style: pw.TextStyle(font: bold, fontSize: 13)),
                        pw.SizedBox(height: 8),
                        pw.BarcodeWidget(
                          barcode: pw.Barcode.qrCode(),
                          data: dutiesQrPayload,
                          width: 140,
                          height: 140,
                        ),
                      ],
                    ),
                    pw.Column(
                      children: [
                        pw.Text('Add Missing Kitchen Items', style: pw.TextStyle(font: bold, fontSize: 13)),
                        pw.SizedBox(height: 8),
                        pw.BarcodeWidget(
                          barcode: pw.Barcode.qrCode(),
                          data: shoppingQrPayload,
                          width: 140,
                          height: 140,
                        ),
                      ],
                    ),
                  ],
                ),
                pw.SizedBox(height: 20),
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(14),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey500),
                    borderRadius: pw.BorderRadius.circular(10),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Roster Snapshot (${DateFormat("EEEE, dd MMM yyyy").format(now)})',
                        style: pw.TextStyle(font: bold, fontSize: 13),
                      ),
                      pw.SizedBox(height: 8),
                      pw.Text('Kitchen Today: ${duties.kitchenMember?.name ?? "—"}', style: pw.TextStyle(font: regular, fontSize: 11.5)),
                      pw.Text('Laundry Pair: ${duties.laundryMembers.map((m) => m.name).join(" & ")}', style: pw.TextStyle(font: regular, fontSize: 11.5)),
                      pw.Text('Bathrooms (Fri/Sun): B1: ${b1?.name ?? "—"} | B2: ${b2?.name ?? "—"}', style: pw.TextStyle(font: regular, fontSize: 11.5)),
                      pw.Text('Rooms (Fri/Sun): R1: ${r1?.name ?? "—"} | R2: ${r2?.name ?? "—"} | R3: ${r3?.name ?? "—"}', style: pw.TextStyle(font: regular, fontSize: 11.5)),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      );

      final Uint8List pdfBytes = await pdf.save();
      final savedLocation = await saveOrOpenPdfBytes(pdfBytes, 'MAXWIN_104_Fridge_Poster.pdf');
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            kIsWeb
                ? '🖨️ Printable Fridge QR Poster opened for print/save ($savedLocation)'
                : '🖨️ Printable Fridge QR Poster saved: $savedLocation',
          ),
          backgroundColor: AppTheme.brightGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Poster PDF export note: $e'), backgroundColor: AppTheme.brightOrange),
      );
    }
  }

  // Use Dialog instead of AlertDialog so QrImageView (which uses LayoutBuilder)
  // never fails Flutter's IntrinsicWidth layout assertion.
  await showDialog(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: AppTheme.surfaceColor(context),
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.qr_code_2_rounded, color: AppTheme.brightCyan),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Printable Fridge QR Poster',
                        style: TextStyle(fontFamily: 'Poppins', fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Stick this poster on the flat fridge so any flatmate can scan to check today\'s duties or add missing kitchen items.',
                  style: TextStyle(fontSize: 11.5, color: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted),
                ),
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.spaceEvenly,
                  spacing: 14,
                  runSpacing: 12,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                          child: SizedBox(
                            width: 105,
                            height: 105,
                            child: QrImageView(data: dutiesQrPayload, version: QrVersions.auto, size: 105),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text("Today's Duties", style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.brightOrange)),
                      ],
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                          child: SizedBox(
                            width: 105,
                            height: 105,
                            child: QrImageView(data: shoppingQrPayload, version: QrVersions.auto, size: 105),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text('Add Kitchen Item', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.brightGreen)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Kitchen: ${duties.kitchenMember?.name ?? "—"}\n'
                    'Laundry: ${duties.laundryMembers.map((m) => m.name).join(" & ")}\n'
                    'Bathrooms: B1 ${b1?.name ?? "—"} | B2 ${b2?.name ?? "—"}\n'
                    'Rooms: R1 ${r1?.name ?? "—"} | R2 ${r2?.name ?? "—"} | R3 ${r3?.name ?? "—"}',
                    style: const TextStyle(fontSize: 11, height: 1.4),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
                    TextButton.icon(
                      icon: const Icon(Icons.share_rounded, size: 16, color: Color(0xFF25D366)),
                      label: const Text('WhatsApp Links', style: TextStyle(color: Color(0xFF25D366), fontWeight: FontWeight.bold)),
                      onPressed: () async {
                        await WhatsAppHelper.openChat(
                          message: '📌 *MAXWIN 104 Fridge Quick Links*\n• Today\'s Duties: $dutiesQrPayload\n• Add Missing Kitchen Items: $shoppingQrPayload',
                          context: context,
                        );
                      },
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.brightCyan, foregroundColor: Colors.black),
                      icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                      label: const Text('Save A4 PDF', style: TextStyle(fontWeight: FontWeight.bold)),
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await exportPosterPdf();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
