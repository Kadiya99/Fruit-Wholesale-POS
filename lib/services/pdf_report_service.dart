import 'dart:io';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/app_strings.dart';
import '../models/fruit_catalog_item.dart';
import '../models/shop_settings.dart';
import '../models/vendor_settlement.dart';
import 'database_service.dart';

class PdfReportService {
  static final _money = NumberFormat('#,##0.00');
  static final _dateFmt = DateFormat('yyyy-MM-dd HH:mm');

  static Future<void> shareImageReceiptAsPdf({
    required Uint8List receiptPngBytes,
    required String title,
  }) async {
    final doc = pw.Document();
    final image = pw.MemoryImage(receiptPngBytes);

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(8),
        build: (_) => pw.Center(
          child: pw.Image(image, fit: pw.BoxFit.contain),
        ),
      ),
    );

    await Printing.sharePdf(
      bytes: await doc.save(),
      filename: '$title.pdf',
    );
  }

  static Future<void> shareImageReceiptAsPng({
    required Uint8List receiptPngBytes,
    required String title,
  }) async {
    final safeName =
        title.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_').replaceAll('..', '_');
    final tempDir = await getTemporaryDirectory();
    final filePath = p.join(
      tempDir.path,
      '${safeName.isEmpty ? 'receipt' : safeName}.png',
    );
    final file = File(filePath);
    await file.writeAsBytes(receiptPngBytes, flush: true);
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'image/png')],
      subject: title,
    );
  }

  static Future<void> shareDailySummaryPdf({
    required DailyReportSummary summary,
    required List<Map<String, dynamic>> commissionRows,
    required ShopSettings settings,
  }) async {
    final doc = pw.Document();
    pw.MemoryImage? logo;
    if (settings.companyLogoPath != null &&
        File(settings.companyLogoPath!).existsSync()) {
      logo = pw.MemoryImage(
        await File(settings.companyLogoPath!).readAsBytes(),
      );
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (ctx) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    settings.shopNameEn,
                    style: const pw.TextStyle(
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(settings.address),
                  pw.Text(settings.phone),
                ],
              ),
              if (logo != null) pw.Image(logo, width: 64, height: 64),
            ],
          ),
          pw.Divider(),
          pw.Text(
            'Daily Sales & 10% Commission Report - ${DateFormat('yyyy-MM-dd').format(summary.date)}',
            style: const pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: ['Metric', 'Amount (Rs.)'],
            data: [
              ['Total Invoices', '${summary.invoiceCount}'],
              ['Total Sales', _money.format(summary.totalSales)],
              ['Cash Sales', _money.format(summary.cashSales)],
              ['Partial Cash Collected', _money.format(summary.partialCashCollected)],
              ['Credit Given', _money.format(summary.creditGiven)],
              ['Credit Payments Collected', _money.format(summary.creditPaymentsCollected)],
              ['Total Cash in Hand', _money.format(summary.totalCashInHand)],
              ['Shop Commission (10%)', _money.format(summary.totalCommission)],
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Batch Commission Breakdown',
            style: const pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headers: ['Batch', 'Vendor', 'Kg', 'Gross Sales', '10% Comm.', '90% Vendor'],
            data: commissionRows
                .map((r) => [
                      r['batch_code'] ?? '',
                      r['vendor_name'] ?? '',
                      ((r['total_kg'] as num?)?.toDouble() ?? 0).toStringAsFixed(1),
                      _money.format((r['gross_sales'] as num?)?.toDouble() ?? 0),
                      _money.format((r['commission_amount'] as num?)?.toDouble() ?? 0),
                      _money.format((r['vendor_amount'] as num?)?.toDouble() ?? 0),
                    ])
                .toList(),
          ),
        ],
      ),
    );

    final stamp = DateFormat('yyyy-MM-dd').format(summary.date);
    await Printing.sharePdf(
      bytes: await doc.save(),
      filename: 'daily_report_$stamp.pdf',
    );
  }

  static Future<void> shareVendorSettlementPdf({
    required VendorSettlement settlement,
    required ShopSettings settings,
  }) async {
    final doc = pw.Document();
    pw.MemoryImage? logo;
    if (settings.companyLogoPath != null &&
        File(settings.companyLogoPath!).existsSync()) {
      logo = pw.MemoryImage(
        await File(settings.companyLogoPath!).readAsBytes(),
      );
    }

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        build: (_) {
          var textStyle = const pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold);
          return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      settings.shopNameEn,
                      style: const pw.TextStyle(
                        fontSize: 18,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(settings.address),
                  ],
                ),
                if (logo != null) pw.Image(logo, width: 52, height: 52),
              ],
            ),
            pw.Divider(),
            pw.Text(
              'Vendor Settlement Statement (${settlement.settlementNo})',
              style: const pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.Center(
              child: pw.Text(
                settlement.vendorName,
                style: const pw.TextStyle(
                  fontSize: 15,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text('Date: ${_dateFmt.format(settlement.settledAt)}'),
            if (settlement.batchCode != null)
              pw.Text('Batch: ${settlement.batchCode}'),
            pw.SizedBox(height: 10),
            if (settlement.items.isNotEmpty) ...[
              pw.Text(
                'Sold Items',
                style:
                    textStyle,
              ),
              pw.SizedBox(height: 4),
              pw.TableHelper.fromTextArray(
                headers: ['Item', 'Batch', 'Qty', 'Price', 'Total'],
                data: settlement.items
                    .map((item) => [
                          FruitCatalogItem.resolveForLanguage(
                            item.fruitName,
                            AppLanguage.en,
                          ),
                          item.batchCode,
                          (item.crates > 0 && item.weightKg > 0.001)
                              ? '${item.crates} Box / ${item.weightKg.toStringAsFixed(1)} Kg'
                              : ((item.pricedByBox ||
                                      (item.weightKg <= 0.001 &&
                                          item.crates > 0))
                                  ? '${item.crates} Box'
                                  : '${item.weightKg.toStringAsFixed(1)} Kg'),
                          item.unitPrice.toStringAsFixed(0),
                          _money.format(item.lineTotal),
                        ])
                    .toList(),
              ),
              pw.SizedBox(height: 10),
            ],
            pw.TableHelper.fromTextArray(
              headers: ['Description', 'Amount (Rs.)'],
              data: [
                if (settlement.totalBoxesSold > 0)
                  ['Boxes Sold', '${settlement.totalBoxesSold}'],
                ['Gross Sales', _money.format(settlement.grossSales)],
                ['Commission', '- ${_money.format(settlement.commissionAmount)}'],
                ['Labor Charge', '- ${_money.format(settlement.laborCharge)}'],
                ['Transport Charge', '- ${_money.format(settlement.transportCharge)}'],
                ['Net Payable to Vendor', _money.format(settlement.netPayable)],
              ],
            ),
          ],
        );
        },
      ),
    );

    await Printing.sharePdf(
      bytes: await doc.save(),
      filename: 'vendor_settlement_${settlement.settlementNo.replaceAll('#', '')}.pdf',
    );
  }
}
