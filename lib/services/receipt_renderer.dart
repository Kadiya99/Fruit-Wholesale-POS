import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';

import '../l10n/app_strings.dart';
import '../models/customer.dart';
import '../models/fruit_catalog_item.dart';
import '../models/labor_payment.dart';
import '../models/sale.dart';
import '../models/sale_return.dart';
import '../models/shop_settings.dart';
import '../models/vendor_settlement.dart';
import 'database_service.dart';

class RenderedReceipt {
  final Uint8List previewPngBytes;
  final List<int> escPosBytes;
  final Uint8List? sharePngBytes;

  const RenderedReceipt({
    required this.previewPngBytes,
    required this.escPosBytes,
    this.sharePngBytes,
  });

  /// Color PNG used when sharing the bill (PNG or PDF) — uses Company Logo header, never B&W thermal header.
  Uint8List get effectiveSharePngBytes => sharePngBytes ?? previewPngBytes;
}

class NonStockBillItem {
  final String itemName;
  final double quantity;
  final double unitPrice;
  final int boxes;

  const NonStockBillItem({
    required this.itemName,
    required this.quantity,
    required this.unitPrice,
    this.boxes = 0,
  });

  double get lineTotal => quantity * unitPrice;
}

class ReceiptRenderer {
  /// Updated automatically by [AppState] whenever license status changes.
  static bool activeIsFullAccess = true;

  static const String freeTierBrandingLine1 = 'Fruit Wholesale POS by Harshana';
  static const String freeTierBrandingLine2 = 'Contact +94750750651';

  static final _moneyFmt = NumberFormat('#,##0.00');
  static final _dateFmt = DateFormat('yyyy-MM-dd');
  static final _timeFmt = DateFormat('HH:mm');

  static void _addShopHeaderLines(
    List<_ReceiptElement> lines,
    ShopSettings settings,
    AppStrings strings,
    int width,
  ) {
    final hasActiveThermalHeader = activeIsFullAccess &&
        settings.thermalHeaderPath != null &&
        settings.thermalHeaderPath!.trim().isNotEmpty;
    final shouldShow = settings.showShopDetailsOnBill || !hasActiveThermalHeader;
    if (!shouldShow) return;

    final shopName = settings.activeShopName(settings.language).trim();
    if (shopName.isNotEmpty) {
      lines.add(_TextLine(
        shopName,
        fontSize: width > 400 ? 28 : 22,
        bold: true,
        align: TextAlign.center,
      ));
    }
    if (settings.address.trim().isNotEmpty) {
      lines.add(_TextLine(
        settings.address.trim(),
        fontSize: width > 400 ? 19 : 15,
        align: TextAlign.center,
      ));
    }
    final validPhones =
        settings.phones.map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    if (validPhones.isNotEmpty) {
      // Group up to 2 numbers per line so multiple numbers look crisp on 58mm & 80mm paper
      for (int i = 0; i < validPhones.length; i += 2) {
        final chunk = validPhones.sublist(
          i,
          (i + 2 <= validPhones.length) ? i + 2 : validPhones.length,
        );
        final prefix = i == 0 ? '${strings.rcTel}: ' : '';
        lines.add(_TextLine(
          '$prefix${chunk.join(' / ')}',
          fontSize: width > 400 ? 19 : 15,
          align: TextAlign.center,
        ));
      }
    }
  }

  static int contrastToTextThreshold(int contrast) =>
      (100 + contrast.clamp(0, 100) * 1.4).round().clamp(80, 240);

  static int contrastToLogoThreshold(int contrast) =>
      (85 + contrast.clamp(0, 100) * 1.4).round().clamp(70, 235);

  static void _addFooterLines(
    List<_ReceiptElement> lines,
    ShopSettings settings,
    AppStrings strings,
    int width, {
    bool? isFullAccess,
  }) {
    final full = isFullAccess ?? activeIsFullAccess;
    if (full) {
      final rawFooter = settings.activeFooter(settings.language).trim();
      final footerText = rawFooter.isNotEmpty ? rawFooter : strings.rcThankYou;
      final footerLines = footerText.split('\n');
      final scaledSize = width > 400
          ? settings.footerFontSize
          : (settings.footerFontSize * 0.8).clamp(11.0, 26.0);
      for (int i = 0; i < footerLines.length; i++) {
        final l = footerLines[i].trim();
        if (l.isEmpty) continue;
        lines.add(_TextLine(
          l,
          fontSize: scaledSize,
          bold: settings.footerBold,
          italic: settings.footerItalic,
          underline: settings.footerUnderline,
          align: TextAlign.center,
        ));
      }
      if (settings.showBrandingFooter) {
        lines.add(_TextLine(
          freeTierBrandingLine1,
          fontSize: width > 400 ? 16 : 13,
          bold: true,
          align: TextAlign.center,
        ));
        lines.add(_TextLine(
          freeTierBrandingLine2,
          fontSize: width > 400 ? 15 : 12,
          align: TextAlign.center,
        ));
      }
    } else {
      // Free Tier: custom shop footer is removed; always print app branding footer
      lines.add(_TextLine(
        freeTierBrandingLine1,
        fontSize: width > 400 ? 17 : 13,
        bold: true,
        align: TextAlign.center,
      ));
      lines.add(_TextLine(
        freeTierBrandingLine2,
        fontSize: width > 400 ? 16 : 12,
        align: TextAlign.center,
      ));
    }
  }

  static void _addBankDetailsLines(
    List<_ReceiptElement> lines,
    ShopSettings settings,
    AppStrings strings,
    int width, {
    required bool forceShow,
  }) {
    if (!activeIsFullAccess) return;
    if (!forceShow && !settings.showBankDetailsOnBill) return;
    if (settings.bankName.trim().isEmpty &&
        settings.bankAccountNumber.trim().isEmpty) {
      return;
    }
    lines.add(_Divider());
    lines.add(_TextLine(
      strings.bankDetailsTitle,
      fontSize: width > 400 ? 18 : 14,
      bold: true,
      align: TextAlign.center,
    ));
    if (settings.bankName.trim().isNotEmpty) {
      lines.add(_TextLine(
        '${settings.bankName.trim()}${settings.bankBranch.trim().isNotEmpty ? ' - ${settings.bankBranch.trim()}' : ''}',
        fontSize: width > 400 ? 16 : 13,
        align: TextAlign.center,
      ));
    }
    if (settings.bankAccountName.trim().isNotEmpty) {
      lines.add(_TextLine(
        settings.bankAccountName.trim(),
        fontSize: width > 400 ? 16 : 13,
        align: TextAlign.center,
      ));
    }
    if (settings.bankAccountNumber.trim().isNotEmpty) {
      lines.add(_TextLine(
        'A/C: ${settings.bankAccountNumber.trim()}',
        fontSize: width > 400 ? 18 : 14,
        bold: true,
        align: TextAlign.center,
      ));
    }
  }

  static String _formatItemQty(
    double weightKg,
    int crates, {
    bool pricedByBox = false,
  }) {
    if (pricedByBox || (weightKg <= 0.001 && crates > 0)) {
      return '${crates}Bx';
    }
    return '${weightKg.toStringAsFixed(1)}Kg';
  }

  static String _formatItemNameWithBatch({
    required String rawFruitName,
    required String batchCode,
    required AppLanguage language,
    int crates = 0,
    double weightKg = 0.0,
    bool pricedByBox = false,
  }) {
    final fruit = FruitCatalogItem.resolveForLanguage(rawFruitName, language);
    // When both boxes and weight are present, show the secondary measure in brackets too
    if (crates > 0 && weightKg > 0.001) {
      final extra =
          pricedByBox ? '${weightKg.toStringAsFixed(1)}Kg' : '${crates}Bx';
      return '$fruit ($extra, $batchCode)';
    }
    return '$fruit ($batchCode)';
  }

  static bool _isWalkInCustomer(int? customerId, String customerName) {
    if (customerId == null) return true;
    final norm = customerName.trim().toLowerCase();
    return norm.isEmpty ||
        norm == 'walk-in customer' ||
        norm == 'walk-in' ||
        norm == 'සාමාන්‍ය ගැනුම්කරු';
  }

  static Future<RenderedReceipt> renderSaleReceipt({
    required Sale sale,
    required ShopSettings settings,
    required AppStrings strings,
    bool isShopCopy = false,
  }) async {
    final width = settings.paperWidth.pixelWidth;
    final lines = <_ReceiptElement>[];

    _addShopHeaderLines(lines, settings, strings, width);

    lines.add(_Divider(doubleLine: true));
    if (sale.isCheque) {
      lines.add(_TextLine(
        isShopCopy ? '*** ${strings.shopCopy} ***' : '*** ${strings.customerCopy} ***',
        fontSize: width > 400 ? 19 : 14,
        bold: true,
        align: TextAlign.center,
      ));
    }
    lines.add(_KeyValueLine(strings.rcBillNo, sale.invoiceNo));
    lines.add(_KeyValueLine(
      '${strings.date}: ${_dateFmt.format(sale.createdAt)}',
      '${strings.time}: ${_timeFmt.format(sale.createdAt)}',
    ));
    if (!_isWalkInCustomer(sale.customerId, sale.customerName)) {
      lines.add(_TextLine(
        sale.customerName,
        fontSize: width > 400 ? 24 : 18,
        bold: true,
        align: TextAlign.center,
      ));
    }
    lines.add(_Divider());

    lines.add(_ItemRowLine(
      col1: strings.rcItem,
      col2: strings.rcQtyHeader,
      col3: strings.rcPrice,
      col4: strings.rcTotal,
      bold: true,
    ));
    lines.add(_Divider());

    for (final item in sale.items) {
      lines.add(_ItemRowLine(
        col1: _formatItemNameWithBatch(
          rawFruitName: item.fruitName,
          batchCode: item.batchCode,
          language: settings.language,
          crates: item.crates,
          weightKg: item.weightKg,
          pricedByBox: item.pricedByBox,
        ),
        col2: _formatItemQty(
          item.weightKg,
          item.crates,
          pricedByBox: item.pricedByBox,
        ),
        col3: item.unitPrice.toStringAsFixed(0),
        col4: _moneyFmt.format(item.lineTotal),
      ));
    }

    lines.add(_Divider());
    if (sale.totalBoxes > 0) {
      lines.add(_KeyValueLine(
        strings.rcBoxesPurchased,
        '${sale.totalBoxes}',
      ));
    }
    if (sale.laborCharge > 0 ||
        sale.transportCharge > 0 ||
        sale.discount > 0) {
      lines.add(_KeyValueLine(
        strings.rcSubtotal,
        '${strings.currency} ${_moneyFmt.format(sale.itemsSubtotal)}',
      ));
      if (sale.laborCharge > 0) {
        lines.add(_KeyValueLine(
          strings.laborFee,
          '+ ${strings.currency} ${_moneyFmt.format(sale.laborCharge)}',
        ));
      }
      if (sale.transportCharge > 0) {
        lines.add(_KeyValueLine(
          strings.transportFee,
          '+ ${strings.currency} ${_moneyFmt.format(sale.transportCharge)}',
        ));
      }
      if (sale.discount > 0) {
        lines.add(_KeyValueLine(
          strings.discount,
          '- ${strings.currency} ${_moneyFmt.format(sale.discount)}',
        ));
      }
    }
    lines.add(_KeyValueLine(
      strings.rcGrandTotal,
      '${strings.currency} ${_moneyFmt.format(sale.totalAmount)}',
      bold: true,
      large: true,
    ));
    lines.add(_KeyValueLine(
      strings.rcPaid,
      '${strings.currency} ${_moneyFmt.format(sale.effectivePaidAmount)}',
    ));
    if (sale.remainingBalance > 0.001) {
      lines.add(_KeyValueLine(
        strings.rcBalance,
        '${strings.currency} ${_moneyFmt.format(sale.remainingBalance)}',
        bold: true,
      ));
    }
    if (sale.includePreviousBalance && sale.previousCustomerBalance > 0.001) {
      lines.add(_Divider());
      lines.add(_KeyValueLine(
        strings.previousCreditBalance,
        '${strings.currency} ${_moneyFmt.format(sale.previousCustomerBalance)}',
      ));
      final combinedDue = sale.previousCustomerBalance + sale.remainingBalance;
      lines.add(_KeyValueLine(
        strings.totalOutstandingWithBill,
        '${strings.currency} ${_moneyFmt.format(combinedDue)}',
        bold: true,
        large: true,
      ));
    }
    final modeLabel = sale.isCheque
        ? strings.t('ණයට - චෙක්පත් (Credit - Cheque)', 'Credit (Cheque)')
        : _paymentModeLabel(sale.paymentMode, strings);
    lines.add(_KeyValueLine(
      strings.rcPaymentMethod,
      modeLabel,
    ));
    if (sale.isCheque && sale.chequeNo.trim().isNotEmpty) {
      lines.add(_KeyValueLine(
        strings.t('චෙක්පත් අංකය', 'Cheque No'),
        sale.chequeNo.trim(),
        bold: true,
      ));
    }
    _addBankDetailsLines(
      lines,
      settings,
      strings,
      width,
      forceShow: sale.paymentMode == PaymentMode.bank,
    );
    lines.add(_Divider());
    if (isShopCopy) {
      lines.add(_Spacer(width > 400 ? 74.0 : 56.0));
      lines.add(_TextLine(
        '................................',
        fontSize: width > 400 ? 18 : 14,
        align: TextAlign.center,
      ));
      lines.add(_TextLine(
        strings.customerSignature,
        fontSize: width > 400 ? 18 : 14,
        bold: true,
        align: TextAlign.center,
      ));
      lines.add(_Spacer(8.0));
      lines.add(_Divider());
    }
    _addFooterLines(lines, settings, strings, width);
    lines.add(_Divider(doubleLine: true));

    return _composeReceipt(
      width: width,
      headerImagePath: settings.thermalHeaderPath,
      companyLogoPath: settings.companyLogoPath,
      logoScalePercent: settings.thermalLogoScale,
      printContrast: settings.printContrast,
      billFontScalePercent: settings.billFontScalePercent,
      elements: lines,
    );
  }

  static Future<RenderedReceipt> renderDailySalesReportReceipt({
    required DailyReportSummary summary,
    required ShopSettings settings,
    required AppStrings strings,
    String? sectionTitle,
    List<String> detailLines = const [],
    List<SaleItem> soldItems = const [],
  }) async {
    final width = settings.paperWidth.pixelWidth;
    final lines = <_ReceiptElement>[];

    _addShopHeaderLines(lines, settings, strings, width);
    lines.add(_Divider(doubleLine: true));
    lines.add(_TextLine(
      sectionTitle ?? strings.dailySalesReport,
      fontSize: width > 400 ? 22 : 17,
      bold: true,
      align: TextAlign.center,
    ));
    lines.add(_KeyValueLine(
      strings.date,
      _dateFmt.format(summary.date),
    ));
    lines.add(_Divider());

    if (detailLines.isEmpty) {
      lines.add(_KeyValueLine(
        strings.t('බිල්පත් ගණන', 'Total Invoices'),
        '${summary.invoiceCount}',
      ));
      lines.add(_KeyValueLine(
        strings.todaySales,
        '${strings.currency} ${_moneyFmt.format(summary.totalSales)}',
        bold: true,
      ));
      lines.add(_KeyValueLine(
        strings.cashSales,
        '${strings.currency} ${_moneyFmt.format(summary.cashSales + summary.partialCashCollected)}',
      ));
      if (summary.bankSales > 0.001) {
        lines.add(_KeyValueLine(
          strings.bankSales,
          '${strings.currency} ${_moneyFmt.format(summary.bankSales)}',
        ));
      }
      lines.add(_KeyValueLine(
        strings.creditSales,
        '${strings.currency} ${_moneyFmt.format(summary.creditGiven)}',
      ));
      lines.add(_KeyValueLine(
        strings.creditCollected,
        '${strings.currency} ${_moneyFmt.format(summary.creditPaymentsCollected)}',
      ));
      lines.add(_KeyValueLine(
        strings.todayReturns,
        '${strings.currency} ${_moneyFmt.format(summary.totalReturns)}',
      ));
      lines.add(_KeyValueLine(
        strings.laborPaymentsToday,
        '${strings.currency} ${_moneyFmt.format(summary.laborPaymentsTotal)}',
      ));
      lines.add(_KeyValueLine(
        strings.todayCommission,
        '${strings.currency} ${_moneyFmt.format(summary.totalCommission)}',
      ));
      lines.add(_Divider());
      lines.add(_KeyValueLine(
        strings.cashInHand,
        '${strings.currency} ${_moneyFmt.format(summary.totalCashInHand)}',
        bold: true,
        large: true,
      ));
      if (soldItems.isNotEmpty) {
        lines.add(_Divider());
        lines.add(_TextLine(
          strings.t('විකුණු අයිතම සහ මිල (Sold Items)', 'SOLD ITEMS & PRICES'),
          bold: true,
          align: TextAlign.center,
        ));
        lines.add(_Divider());
        lines.add(_ItemRowLine(
          col1: strings.rcItem,
          col2: strings.rcQtyHeader,
          col3: strings.rcPrice,
          col4: strings.rcTotal,
          bold: true,
        ));
        lines.add(_Divider());
        for (final item in soldItems) {
          lines.add(_ItemRowLine(
            col1: _formatItemNameWithBatch(
              rawFruitName: item.fruitName,
              batchCode: item.batchCode,
              language: settings.language,
              crates: item.crates,
              weightKg: item.weightKg,
              pricedByBox: item.pricedByBox,
            ),
            col2: _formatItemQty(
              item.weightKg,
              item.crates,
              pricedByBox: item.pricedByBox,
            ),
            col3: item.unitPrice.toStringAsFixed(0),
            col4: _moneyFmt.format(item.lineTotal),
          ));
        }
      }
    } else {
      for (final d in detailLines) {
        lines.add(_TextLine(d, fontSize: width > 400 ? 18 : 14));
      }
    }

    lines.add(_Divider());
    _addFooterLines(lines, settings, strings, width);
    lines.add(_Divider(doubleLine: true));

    return _composeReceipt(
      width: width,
      headerImagePath: settings.thermalHeaderPath,
      companyLogoPath: settings.companyLogoPath,
      logoScalePercent: settings.thermalLogoScale,
      printContrast: settings.printContrast,
      billFontScalePercent: settings.billFontScalePercent,
      elements: lines,
    );
  }

  static Future<RenderedReceipt> renderLaborPaymentReceipt({
    required LaborPayment payment,
    required ShopSettings settings,
    required AppStrings strings,
  }) async {
    final width = settings.paperWidth.pixelWidth;
    final lines = <_ReceiptElement>[];

    _addShopHeaderLines(lines, settings, strings, width);
    lines.add(_Divider(doubleLine: true));
    lines.add(_TextLine(
      strings.laborPayment,
      fontSize: width > 400 ? 22 : 17,
      bold: true,
      align: TextAlign.center,
    ));
    lines.add(_Divider());
    lines.add(_KeyValueLine(strings.rcBillNo, payment.voucherNo));
    lines.add(_KeyValueLine(
      strings.paymentMode,
      payment.isBank ? strings.bank : strings.cash,
    ));
    lines.add(_KeyValueLine(
      '${strings.date}: ${_dateFmt.format(payment.paidAt)}',
      '${strings.time}: ${_timeFmt.format(payment.paidAt)}',
    ));
    lines.add(_TextLine(
      payment.workerName,
      fontSize: width > 400 ? 24 : 18,
      bold: true,
      align: TextAlign.center,
    ));
    lines.add(_Divider());
    lines.add(_KeyValueLine(
      strings.amount,
      '${strings.currency} ${_moneyFmt.format(payment.amount)}',
      bold: true,
      large: true,
    ));
    if (payment.notes.trim().isNotEmpty) {
      lines.add(_TextLine('${strings.notes}: ${payment.notes}'));
    }
    lines.add(_Divider());
    _addFooterLines(lines, settings, strings, width);
    lines.add(_Divider(doubleLine: true));

    return _composeReceipt(
      width: width,
      headerImagePath: settings.thermalHeaderPath,
      companyLogoPath: settings.companyLogoPath,
      logoScalePercent: settings.thermalLogoScale,
      printContrast: settings.printContrast,
      billFontScalePercent: settings.billFontScalePercent,
      elements: lines,
    );
  }

  static Future<RenderedReceipt> renderReturnReceipt({
    required SaleReturn saleReturn,
    required ShopSettings settings,
    required AppStrings strings,
  }) async {
    final width = settings.paperWidth.pixelWidth;
    final lines = <_ReceiptElement>[];

    _addShopHeaderLines(lines, settings, strings, width);

    lines.add(_Divider(doubleLine: true));
    lines.add(_TextLine(
      strings.rcReturnTitle,
      fontSize: width > 400 ? 22 : 17,
      bold: true,
      align: TextAlign.center,
    ));
    lines.add(_Divider());
    lines.add(_KeyValueLine(strings.rcReturnNo, saleReturn.returnNo));
    lines.add(_KeyValueLine(strings.rcOriginalBill, saleReturn.invoiceNo));
    lines.add(_KeyValueLine(
      '${strings.date}: ${_dateFmt.format(saleReturn.createdAt)}',
      '${strings.time}: ${_timeFmt.format(saleReturn.createdAt)}',
    ));
    if (!_isWalkInCustomer(saleReturn.customerId, saleReturn.customerName)) {
      lines.add(_TextLine(
        saleReturn.customerName,
        fontSize: width > 400 ? 24 : 18,
        bold: true,
        align: TextAlign.center,
      ));
    }
    lines.add(_Divider());
    lines.add(_ItemRowLine(
      col1: strings.rcItem,
      col2: strings.rcQtyHeader,
      col3: strings.rcPrice,
      col4: strings.rcTotal,
      bold: true,
    ));
    lines.add(_Divider());
    lines.add(_ItemRowLine(
      col1: _formatItemNameWithBatch(
        rawFruitName: saleReturn.fruitName,
        batchCode: saleReturn.batchCode,
        language: settings.language,
        crates: saleReturn.crates,
        weightKg: saleReturn.weightKg,
        pricedByBox: saleReturn.weightKg <= 0.001 && saleReturn.crates > 0,
      ),
      col2: _formatItemQty(saleReturn.weightKg, saleReturn.crates),
      col3: saleReturn.unitPrice.toStringAsFixed(0),
      col4: _moneyFmt.format(saleReturn.returnAmount),
    ));
    lines.add(_Divider());
    lines.add(_KeyValueLine(
      strings.rcRefundAmount,
      '${strings.currency} ${_moneyFmt.format(saleReturn.returnAmount)}',
      bold: true,
      large: true,
    ));
    lines.add(_KeyValueLine(
      strings.refundMode,
      saleReturn.refundMode == ReturnRefundMode.cash
          ? strings.refundCash
          : strings.refundReduceCredit,
    ));
    if (saleReturn.reason.trim().isNotEmpty) {
      lines.add(_TextLine('${strings.notes}: ${saleReturn.reason}'));
    }
    lines.add(_Divider());
    _addFooterLines(lines, settings, strings, width);
    lines.add(_Divider(doubleLine: true));

    return _composeReceipt(
      width: width,
      headerImagePath: settings.thermalHeaderPath,
      companyLogoPath: settings.companyLogoPath,
      logoScalePercent: settings.thermalLogoScale,
      printContrast: settings.printContrast,
      billFontScalePercent: settings.billFontScalePercent,
      elements: lines,
    );
  }

  static Future<RenderedReceipt> renderCreditPaymentReceipt({
    required CreditPayment payment,
    required ShopSettings settings,
    required AppStrings strings,
  }) async {
    final width = settings.paperWidth.pixelWidth;
    final lines = <_ReceiptElement>[];

    _addShopHeaderLines(lines, settings, strings, width);

    lines.add(_Divider(doubleLine: true));
    lines.add(_TextLine(
      strings.rcCreditPaymentTitle,
      fontSize: width > 400 ? 22 : 17,
      bold: true,
      align: TextAlign.center,
    ));
    lines.add(_Divider());
    lines.add(_KeyValueLine(strings.rcBillNo, payment.receiptNo));
    lines.add(_KeyValueLine(
      '${strings.date}: ${_dateFmt.format(payment.paidAt)}',
      '${strings.time}: ${_timeFmt.format(payment.paidAt)}',
    ));
    lines.add(_TextLine(
      payment.customerName,
      fontSize: width > 400 ? 24 : 18,
      bold: true,
      align: TextAlign.center,
    ));
    lines.add(_Divider());
    lines.add(_KeyValueLine(
      strings.rcPrevBalance,
      '${strings.currency} ${_moneyFmt.format(payment.previousBalance)}',
    ));
    lines.add(_KeyValueLine(
      strings.rcPaid,
      '${strings.currency} ${_moneyFmt.format(payment.amount)}',
      bold: true,
      large: true,
    ));
    lines.add(_KeyValueLine(
      strings.rcNewBalance,
      '${strings.currency} ${_moneyFmt.format(payment.remainingBalance)}',
      bold: true,
    ));
    if (payment.notes.trim().isNotEmpty) {
      lines.add(_TextLine('${strings.notes}: ${payment.notes}'));
    }
    lines.add(_Divider());
    _addFooterLines(lines, settings, strings, width);
    lines.add(_Divider(doubleLine: true));

    return _composeReceipt(
      width: width,
      headerImagePath: settings.thermalHeaderPath,
      companyLogoPath: settings.companyLogoPath,
      logoScalePercent: settings.thermalLogoScale,
      printContrast: settings.printContrast,
      billFontScalePercent: settings.billFontScalePercent,
      elements: lines,
    );
  }

  static Future<RenderedReceipt> renderVendorSettlementReceipt({
    required VendorSettlement settlement,
    required ShopSettings settings,
    required AppStrings strings,
  }) async {
    final width = settings.paperWidth.pixelWidth;
    final lines = <_ReceiptElement>[];

    _addShopHeaderLines(lines, settings, strings, width);

    lines.add(_Divider(doubleLine: true));
    lines.add(_TextLine(
      strings.rcVendorSettlementTitle,
      fontSize: width > 400 ? 22 : 17,
      bold: true,
      align: TextAlign.center,
    ));
    lines.add(_Divider());
    lines.add(_KeyValueLine(strings.rcBillNo, settlement.settlementNo));
    lines.add(_KeyValueLine(
      strings.paymentMode,
      settlement.paymentMethod == 'bank' ? strings.bank : strings.cash,
    ));
    lines.add(_KeyValueLine(
      '${strings.date}: ${_dateFmt.format(settlement.settledAt)}',
      '${strings.time}: ${_timeFmt.format(settlement.settledAt)}',
    ));
    lines.add(_TextLine(
      settlement.vendorName,
      fontSize: width > 400 ? 24 : 18,
      bold: true,
      align: TextAlign.center,
    ));
    if (settlement.batchCode != null) {
      lines.add(_KeyValueLine(strings.batchCode, settlement.batchCode!));
    }

    if (settlement.items.isNotEmpty) {
      lines.add(_Divider());
      lines.add(_ItemRowLine(
        col1: strings.rcItem,
        col2: strings.rcQtyHeader,
        col3: strings.rcPrice,
        col4: strings.rcTotal,
        bold: true,
      ));
      lines.add(_Divider());
      for (final item in settlement.items) {
        lines.add(_ItemRowLine(
          col1: _formatItemNameWithBatch(
            rawFruitName: item.fruitName,
            batchCode: item.batchCode,
            language: settings.language,
            crates: item.crates,
            weightKg: item.weightKg,
            pricedByBox: item.pricedByBox,
          ),
          col2: _formatItemQty(
            item.weightKg,
            item.crates,
            pricedByBox: item.pricedByBox,
          ),
          col3: item.unitPrice.toStringAsFixed(0),
          col4: _moneyFmt.format(item.lineTotal),
        ));
      }
    }

    if (settlement.returns.isNotEmpty) {
      lines.add(_Divider());
      lines.add(_TextLine(strings.rcReturns, bold: true));
      for (final ret in settlement.returns) {
        lines.add(_ItemRowLine(
          col1: _formatItemNameWithBatch(
            rawFruitName: ret.fruitName,
            batchCode: ret.batchCode,
            language: settings.language,
            crates: ret.crates,
            weightKg: ret.weightKg,
            pricedByBox: ret.weightKg <= 0.001 && ret.crates > 0,
          ),
          col2: '-${_formatItemQty(ret.weightKg, ret.crates)}',
          col3: ret.unitPrice.toStringAsFixed(0),
          col4: '-${_moneyFmt.format(ret.returnAmount)}',
        ));
      }
    }

    if (settlement.damagedBatches.isNotEmpty) {
      lines.add(_Divider());
      lines.add(_TextLine(
        strings.t('නාස්ති තොග (Damage Stock)', 'DAMAGE STOCK'),
        bold: true,
      ));
      for (final dmg in settlement.damagedBatches) {
        final fruit = FruitCatalogItem.resolveForLanguage(
          dmg.fruitName,
          settings.language,
        );
        final qtyStr = dmg.isBoxes
            ? '${dmg.damagedCrates} ${strings.unitBoxes}'
            : '${dmg.damagedWeightKg.toStringAsFixed(1)} Kg';
        final noteSuffix =
            dmg.damageNotes.trim().isNotEmpty ? ' (${dmg.damageNotes.trim()})' : '';
        lines.add(_KeyValueLine(
          '$fruit [${dmg.batchCode}]$noteSuffix',
          qtyStr,
        ));
      }
    }

    lines.add(_Divider());
    if (settlement.totalBoxesSold > 0) {
      lines.add(_KeyValueLine(
        strings.rcBoxesSold,
        '${settlement.totalBoxesSold}',
      ));
    }
    lines.add(_KeyValueLine(
      strings.grossSales,
      '${strings.currency} ${_moneyFmt.format(settlement.grossSales)}',
    ));
    lines.add(_KeyValueLine(
      strings.rcCommission,
      '- ${strings.currency} ${_moneyFmt.format(settlement.commissionAmount)}',
    ));
    if (settlement.laborCharge > 0) {
      lines.add(_KeyValueLine(
        strings.laborFee,
        '- ${strings.currency} ${_moneyFmt.format(settlement.laborCharge)}',
      ));
    }
    if (settlement.transportCharge > 0) {
      lines.add(_KeyValueLine(
        strings.transportFee,
        '- ${strings.currency} ${_moneyFmt.format(settlement.transportCharge)}',
      ));
    }
    lines.add(_Divider());
    lines.add(_KeyValueLine(
      strings.netPayable,
      '${strings.currency} ${_moneyFmt.format(settlement.netPayable)}',
      bold: true,
      large: true,
    ));
    if (settlement.notes.trim().isNotEmpty) {
      lines.add(_TextLine('${strings.notes}: ${settlement.notes}'));
    }
    lines.add(_Divider());
    _addFooterLines(lines, settings, strings, width);
    lines.add(_Divider(doubleLine: true));

    return _composeReceipt(
      width: width,
      headerImagePath: settings.thermalHeaderPath,
      companyLogoPath: settings.companyLogoPath,
      logoScalePercent: settings.thermalLogoScale,
      printContrast: settings.printContrast,
      billFontScalePercent: settings.billFontScalePercent,
      elements: lines,
    );
  }

  static Future<RenderedReceipt> renderTestPrint({
    required ShopSettings settings,
    required AppStrings strings,
    bool simulateThermalMonochrome = false,
  }) async {
    final width = settings.paperWidth.pixelWidth;
    final lines = <_ReceiptElement>[];

    _addShopHeaderLines(lines, settings, strings, width);
    lines.add(_Divider(doubleLine: true));
    lines.add(_TextLine(
      strings.t(
        'තර්මල් ප්‍රින්ටර් පරීක්ෂණ මුද්‍රණය',
        'Thermal Printer Test Print',
      ),
      fontSize: width > 400 ? 22 : 17,
      bold: true,
      align: TextAlign.center,
    ));
    final connInfo = switch (settings.printerType) {
      PrinterConnectionType.bluetooth =>
        'BT: ${settings.bluetoothPrinterName.isNotEmpty ? settings.bluetoothPrinterName : settings.bluetoothPrinterAddress}',
      PrinterConnectionType.usb =>
        'USB: ${settings.usbPrinterName.isNotEmpty ? settings.usbPrinterName : 'Auto USB'}',
      PrinterConnectionType.wifi =>
        'Wi-Fi: ${settings.printerIp}:${settings.printerPort}',
    };
    lines.add(_TextLine(
      '$connInfo (${settings.paperWidth.mm}mm)',
      align: TextAlign.center,
    ));
    lines.add(_TextLine(
      'Logo ${settings.thermalLogoScale}% | Contrast ${settings.printContrast}%',
      align: TextAlign.center,
    ));
    lines.add(_TextLine(
      'සිංහල යුනිකෝඩ් මුද්‍රණ පරීක්ෂාව ✓',
      align: TextAlign.center,
    ));
    lines.add(_Divider());
    _addFooterLines(lines, settings, strings, width);
    lines.add(_Divider(doubleLine: true));

    return _composeReceipt(
      width: width,
      headerImagePath: settings.thermalHeaderPath,
      companyLogoPath: settings.companyLogoPath,
      logoScalePercent: settings.thermalLogoScale,
      printContrast: settings.printContrast,
      billFontScalePercent: settings.billFontScalePercent,
      simulateThermalMonochrome: simulateThermalMonochrome,
      elements: lines,
    );
  }

  /// Renders a Non-Stock Quick Bill (no invoice number, does not affect stock/sales DB).
  static Future<RenderedReceipt> renderNonStockBillReceipt({
    required List<NonStockBillItem> items,
    required ShopSettings settings,
    required AppStrings strings,
    String customerName = '',
  }) async {
    final width = settings.paperWidth.pixelWidth;
    final now = DateTime.now();
    final lines = <_ReceiptElement>[];

    _addShopHeaderLines(lines, settings, strings, width);
    lines.add(_Divider(doubleLine: true));
    lines.add(_KeyValueLine(
      '${strings.date}: ${_dateFmt.format(now)}',
      '${strings.time}: ${_timeFmt.format(now)}',
    ));
    if (customerName.trim().isNotEmpty) {
      lines.add(_TextLine(
        customerName.trim(),
        fontSize: width > 400 ? 24 : 18,
        bold: true,
        align: TextAlign.center,
      ));
    }
    lines.add(_Divider());
    lines.add(_ItemRowLine(
      col1: strings.rcItem,
      col2: strings.rcQtyHeader,
      col3: strings.rcPrice,
      col4: strings.rcTotal,
      bold: true,
    ));
    lines.add(_Divider());

    double grandTotal = 0.0;
    int totalBoxes = 0;
    for (final it in items) {
      grandTotal += it.lineTotal;
      totalBoxes += it.boxes;
      final label = it.boxes > 0
          ? '${it.itemName.trim()} (${it.boxes}Bx)'
          : it.itemName.trim();
      final qtyLabel = it.quantity == it.quantity.roundToDouble()
          ? it.quantity.toInt().toString()
          : it.quantity.toStringAsFixed(1);
      lines.add(_ItemRowLine(
        col1: label,
        col2: qtyLabel,
        col3: it.unitPrice.toStringAsFixed(0),
        col4: _moneyFmt.format(it.lineTotal),
      ));
    }
    lines.add(_Divider());
    if (totalBoxes > 0) {
      lines.add(_KeyValueLine(strings.rcBoxesPurchased, '$totalBoxes'));
    }
    lines.add(_KeyValueLine(
      strings.rcGrandTotal,
      '${strings.currency} ${_moneyFmt.format(grandTotal)}',
      bold: true,
      large: true,
    ));
    lines.add(_Divider());
    _addFooterLines(lines, settings, strings, width);
    lines.add(_Divider(doubleLine: true));

    return _composeReceipt(
      width: width,
      headerImagePath: settings.thermalHeaderPath,
      companyLogoPath: settings.companyLogoPath,
      logoScalePercent: settings.thermalLogoScale,
      printContrast: settings.printContrast,
      billFontScalePercent: settings.billFontScalePercent,
      elements: lines,
    );
  }

  static String _paymentModeLabel(PaymentMode mode, AppStrings strings) {
    switch (mode) {
      case PaymentMode.cash:
        return strings.payCash;
      case PaymentMode.credit:
        return strings.payCredit;
      case PaymentMode.partial:
        return strings.payPartial;
      case PaymentMode.bank:
        return strings.payBank;
    }
  }

  static int computeScaledLogoWidth(int paperWidth, int logoScalePercent) {
    final clampedScale = logoScalePercent.clamp(25, 100);
    return (paperWidth * clampedScale / 100.0).round().clamp(48, paperWidth);
  }

  static Future<(img.Image, ui.Image)?> _loadScaledHeaderImage(
    String? path, {
    required int width,
    required int logoScalePercent,
  }) async {
    if (path == null || path.trim().isEmpty || !File(path).existsSync()) {
      return null;
    }
    final rawBytes = await File(path).readAsBytes();
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return null;
    final targetW = computeScaledLogoWidth(width, logoScalePercent);
    final scaled = decoded.width == targetW
        ? decoded
        : img.copyResize(
            decoded,
            width: targetW,
            interpolation: img.Interpolation.average,
          );
    final pngBytes = Uint8List.fromList(img.encodePng(scaled));
    final codec = await ui.instantiateImageCodec(pngBytes);
    final frame = await codec.getNextFrame();
    return (scaled, frame.image);
  }

  static Future<(Uint8List pngBytes, Uint8List rgbaBytes, int totalHeight)>
      _renderCanvasWithHeader({
    required int width,
    required ui.Image? headerUiImg,
    required List<_ReceiptElement> elements,
    required double fontScale,
  }) async {
    final isWide = width > 400;
    final baseFontSize = (isWide ? 20.0 : 15.5) * fontScale;
    final horizontalPad = isWide ? 12.0 : 8.0;
    final contentWidth = width - horizontalPad * 2;

    final painters = <_MeasuredItem>[];
    double yCursor = 8.0;

    if (headerUiImg != null) {
      yCursor += headerUiImg.height.toDouble() + 10.0;
    }

    for (final el in elements) {
      if (el is _Spacer) {
        yCursor += el.height;
      } else if (el is _Divider) {
        painters.add(_MeasuredDivider(y: yCursor, doubleLine: el.doubleLine));
        yCursor += el.doubleLine ? 16.0 : 12.0;
      } else if (el is _TextLine) {
        final tp = _makeTextPainter(
          el.text,
          fontSize: el.fontSize != null ? (el.fontSize! * fontScale) : baseFontSize,
          bold: el.bold,
          italic: el.italic,
          underline: el.underline,
          align: el.align,
          maxWidth: contentWidth,
        );
        painters.add(_MeasuredSingle(y: yCursor, painter: tp));
        yCursor += tp.height + 6.0;
      } else if (el is _KeyValueLine) {
        final size = el.large ? baseFontSize + (4 * fontScale) : baseFontSize;
        final leftTp = _makeTextPainter(
          el.left,
          fontSize: size,
          bold: el.bold,
          align: TextAlign.left,
          maxWidth: contentWidth * 0.58,
        );
        final rightTp = _makeTextPainter(
          el.right,
          fontSize: size,
          bold: el.bold,
          align: TextAlign.right,
          maxWidth: contentWidth * 0.42,
        );
        final rowH =
            leftTp.height > rightTp.height ? leftTp.height : rightTp.height;
        painters.add(_MeasuredPair(y: yCursor, left: leftTp, right: rightTp));
        yCursor += rowH + 6.0;
      } else if (el is _ItemRowLine) {
        final size = (isWide ? 18.0 : 14.0) * fontScale;
        final c1 = _makeTextPainter(
          el.col1,
          fontSize: size,
          bold: el.bold,
          align: TextAlign.left,
          maxWidth: contentWidth * 0.44,
        );
        final c2 = _makeTextPainter(
          el.col2,
          fontSize: size,
          bold: el.bold,
          align: TextAlign.right,
          maxWidth: contentWidth * 0.16,
        );
        final c3 = _makeTextPainter(
          el.col3,
          fontSize: size,
          bold: el.bold,
          align: TextAlign.right,
          maxWidth: contentWidth * 0.18,
        );
        final c4 = _makeTextPainter(
          el.col4,
          fontSize: size,
          bold: el.bold,
          align: TextAlign.right,
          maxWidth: contentWidth * 0.22,
        );
        final rowH = [c1.height, c2.height, c3.height, c4.height]
            .reduce((a, b) => a > b ? a : b);
        painters.add(_MeasuredRow4(
          y: yCursor,
          c1: c1,
          c2: c2,
          c3: c3,
          c4: c4,
        ));
        yCursor += rowH + 6.0;
      }
    }

    final totalHeight = (yCursor + 12.0).ceil();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, width.toDouble(), totalHeight.toDouble()),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width.toDouble(), totalHeight.toDouble()),
      Paint()..color = Colors.white,
    );

    if (headerUiImg != null) {
      final dx = (width - headerUiImg.width) / 2.0;
      canvas.drawImage(headerUiImg, Offset(dx, 8), Paint());
    }

    final linePaint = Paint()
      ..color = Colors.black
      ..strokeWidth = 1.5;

    for (final item in painters) {
      if (item is _MeasuredDivider) {
        final lineY = item.y + 5.0;
        if (item.doubleLine) {
          canvas.drawLine(
            Offset(horizontalPad, lineY),
            Offset(width - horizontalPad, lineY),
            linePaint,
          );
          canvas.drawLine(
            Offset(horizontalPad, lineY + 4),
            Offset(width - horizontalPad, lineY + 4),
            linePaint,
          );
        } else {
          _drawDashedLine(
            canvas,
            horizontalPad,
            width - horizontalPad,
            lineY,
            linePaint,
          );
        }
      } else if (item is _MeasuredSingle) {
        item.painter.paint(canvas, Offset(horizontalPad, item.y));
      } else if (item is _MeasuredPair) {
        item.left.paint(canvas, Offset(horizontalPad, item.y));
        item.right.paint(
          canvas,
          Offset(
            width - horizontalPad - item.right.width,
            item.y,
          ),
        );
      } else if (item is _MeasuredRow4) {
        final col2End = horizontalPad + contentWidth * 0.60;
        final col3End = horizontalPad + contentWidth * 0.78;
        final col4End = width - horizontalPad;
        item.c1.paint(canvas, Offset(horizontalPad, item.y));
        item.c2.paint(canvas, Offset(col2End - item.c2.width, item.y));
        item.c3.paint(canvas, Offset(col3End - item.c3.width, item.y));
        item.c4.paint(canvas, Offset(col4End - item.c4.width, item.y));
      }
    }

    final picture = recorder.endRecording();
    final renderedImage = await picture.toImage(width, totalHeight);
    final pngByteData =
        await renderedImage.toByteData(format: ui.ImageByteFormat.png);
    final rgbaByteData =
        await renderedImage.toByteData(format: ui.ImageByteFormat.rawRgba);

    return (
      pngByteData!.buffer.asUint8List(),
      rgbaByteData!.buffer.asUint8List(),
      totalHeight,
    );
  }

  static Future<RenderedReceipt> _composeReceipt({
    required int width,
    required String? headerImagePath,
    String? companyLogoPath,
    required int logoScalePercent,
    int printContrast = 55,
    int billFontScalePercent = 100,
    bool simulateThermalMonochrome = false,
    required List<_ReceiptElement> elements,
  }) async {
    final fontScale = billFontScalePercent.clamp(80, 140) / 100.0;

    // 1. B&W Thermal Header Image is ONLY for printing and ONLY for Full Access users.
    final effectiveThermalHeader = activeIsFullAccess ? headerImagePath : null;
    final loadedThermal = await _loadScaledHeaderImage(
      effectiveThermalHeader,
      width: width,
      logoScalePercent: logoScalePercent,
    );
    final img.Image? headerImg = loadedThermal?.$1;
    final ui.Image? headerUiImg = loadedThermal?.$2;

    final (rawPreviewPng, rgbaBytes, totalHeight) =
        await _renderCanvasWithHeader(
      width: width,
      headerUiImg: headerUiImg,
      elements: elements,
      fontScale: fontScale,
    );

    final textThreshold = contrastToTextThreshold(printContrast);
    final logoThreshold = contrastToLogoThreshold(printContrast);

    Uint8List previewPngBytes = rawPreviewPng;
    if (simulateThermalMonochrome) {
      final mono = img.Image(width: width, height: totalHeight);
      final headerCutoffY = headerUiImg != null ? headerUiImg.height + 10 : 0;
      for (int y = 0; y < totalHeight; y++) {
        final thr = y < headerCutoffY ? logoThreshold : textThreshold;
        for (int x = 0; x < width; x++) {
          final o = (y * width + x) * 4;
          final r = rgbaBytes[o];
          final g = rgbaBytes[o + 1];
          final b = rgbaBytes[o + 2];
          final a = rgbaBytes[o + 3];
          final lum = 0.299 * r + 0.587 * g + 0.114 * b;
          final isDark = a > 128 && lum < thr;
          mono.setPixelRgba(
            x,
            y,
            isDark ? 0 : 255,
            isDark ? 0 : 255,
            isDark ? 0 : 255,
            255,
          );
        }
      }
      previewPngBytes = Uint8List.fromList(img.encodePng(mono));
    }

    // 2. Shared bill variant (PNG / PDF): uses Company Logo as header, NEVER B&W thermal header.
    Uint8List sharePngBytes = rawPreviewPng;
    final loadedShareLogo = await _loadScaledHeaderImage(
      companyLogoPath,
      width: width,
      logoScalePercent: logoScalePercent,
    );
    if (loadedShareLogo != null) {
      final (colorSharePng, _, _) = await _renderCanvasWithHeader(
        width: width,
        headerUiImg: loadedShareLogo.$2,
        elements: elements,
        fontScale: fontScale,
      );
      sharePngBytes = colorSharePng;
    } else if (headerUiImg != null) {
      // No Company Logo set, but B&W thermal header is print-only — omit it on shared bills
      final (cleanSharePng, _, _) = await _renderCanvasWithHeader(
        width: width,
        headerUiImg: null,
        elements: elements,
        fontScale: fontScale,
      );
      sharePngBytes = cleanSharePng;
    }

    // 3. Build ESC/POS byte stream (Thermal print uses B&W header only for Full Access)
    final escBytes = <int>[
      0x1B, 0x40, // ESC @ Initialize printer
      0x1B, 0x61, 0x01, // ESC a 1 Center align
    ];

    if (headerImg != null) {
      escBytes.addAll(_encodeImgPackageToGsV0(
        headerImg,
        paperWidth: width,
        luminanceThreshold: logoThreshold,
      ));
    }

    final bodyStartY = headerUiImg != null ? headerUiImg.height + 10 : 0;
    escBytes.addAll(encodeRgbaToGsV0(
      rgbaBytes: rgbaBytes,
      width: width,
      height: totalHeight,
      startY: bodyStartY,
      luminanceThreshold: textThreshold,
    ));

    // Feed 4 lines and partial paper cut
    escBytes.addAll([
      0x1B, 0x64, 0x04, // ESC d 4
      0x1D, 0x56, 0x42, 0x00, // GS V B 0
    ]);

    return RenderedReceipt(
      previewPngBytes: previewPngBytes,
      escPosBytes: escBytes,
      sharePngBytes: sharePngBytes,
    );
  }

  static TextPainter _makeTextPainter(
    String text, {
    required double fontSize,
    bool bold = false,
    bool italic = false,
    bool underline = false,
    TextAlign align = TextAlign.left,
    required double maxWidth,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: Colors.black,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          fontStyle: italic ? FontStyle.italic : FontStyle.normal,
          decoration:
              underline ? TextDecoration.underline : TextDecoration.none,
          height: 1.25,
        ),
      ),
      textAlign: align,
      textDirection: ui.TextDirection.ltr,
    );
    if (align == TextAlign.center) {
      tp.layout(minWidth: maxWidth, maxWidth: maxWidth);
    } else {
      tp.layout(maxWidth: maxWidth);
    }
    return tp;
  }

  static void _drawDashedLine(
    Canvas canvas,
    double startX,
    double endX,
    double y,
    Paint paint,
  ) {
    const dashWidth = 6.0;
    const dashSpace = 4.0;
    double x = startX;
    while (x < endX) {
      final nextX = (x + dashWidth).clamp(startX, endX);
      canvas.drawLine(Offset(x, y), Offset(nextX, y), paint);
      x += dashWidth + dashSpace;
    }
  }

  /// Encodes a `package:image` Image (centered inside `paperWidth`) into ESC/POS `GS v 0` bands.
  static List<int> _encodeImgPackageToGsV0(
    img.Image image, {
    required int paperWidth,
    int luminanceThreshold = 160,
  }) {
    final bytes = <int>[];
    final bytesPerRow = (paperWidth + 7) ~/ 8;
    final xOffset = ((paperWidth - image.width) ~/ 2).clamp(0, paperWidth);
    const maxBandHeight = 256;

    for (int bandStart = 0; bandStart < image.height; bandStart += maxBandHeight) {
      final bandHeight = (bandStart + maxBandHeight <= image.height)
          ? maxBandHeight
          : (image.height - bandStart);

      bytes.addAll([
        0x1D, 0x76, 0x30, 0x00,
        bytesPerRow & 0xFF,
        (bytesPerRow >> 8) & 0xFF,
        bandHeight & 0xFF,
        (bandHeight >> 8) & 0xFF,
      ]);

      for (int y = bandStart; y < bandStart + bandHeight; y++) {
        for (int bx = 0; bx < bytesPerRow; bx++) {
          int byteVal = 0;
          for (int bit = 0; bit < 8; bit++) {
            final paperX = bx * 8 + bit;
            final imgX = paperX - xOffset;
            if (imgX >= 0 && imgX < image.width) {
              final pixel = image.getPixel(imgX, y);
              final r = pixel.r.toInt();
              final g = pixel.g.toInt();
              final b = pixel.b.toInt();
              final a = pixel.a.toInt();
              final luminance = (0.299 * r + 0.587 * g + 0.114 * b);
              if (a > 128 && luminance < luminanceThreshold) {
                byteVal |= (1 << (7 - bit));
              }
            }
          }
          bytes.add(byteVal);
        }
      }
    }
    return bytes;
  }

  /// Encodes raw RGBA bitmap pixels into ESC/POS `GS v 0` raster bit image commands.
  static List<int> encodeRgbaToGsV0({
    required Uint8List rgbaBytes,
    required int width,
    required int height,
    int startY = 0,
    int luminanceThreshold = 175,
  }) {
    final bytes = <int>[];
    final bytesPerRow = (width + 7) ~/ 8;
    const maxBandHeight = 256;

    for (int bandStart = startY; bandStart < height; bandStart += maxBandHeight) {
      final bandHeight = (bandStart + maxBandHeight <= height)
          ? maxBandHeight
          : (height - bandStart);

      bytes.addAll([
        0x1D, 0x76, 0x30, 0x00,
        bytesPerRow & 0xFF,
        (bytesPerRow >> 8) & 0xFF,
        bandHeight & 0xFF,
        (bandHeight >> 8) & 0xFF,
      ]);

      for (int y = bandStart; y < bandStart + bandHeight; y++) {
        for (int bx = 0; bx < bytesPerRow; bx++) {
          int byteVal = 0;
          for (int bit = 0; bit < 8; bit++) {
            final x = bx * 8 + bit;
            if (x < width) {
              final offset = (y * width + x) * 4;
              final r = rgbaBytes[offset];
              final g = rgbaBytes[offset + 1];
              final b = rgbaBytes[offset + 2];
              final a = rgbaBytes[offset + 3];
              final luminance = (0.299 * r + 0.587 * g + 0.114 * b);
              if (a > 128 && luminance < luminanceThreshold) {
                byteVal |= (1 << (7 - bit));
              }
            }
          }
          bytes.add(byteVal);
        }
      }
    }
    return bytes;
  }
}

sealed class _ReceiptElement {}

class _Divider extends _ReceiptElement {
  final bool doubleLine;
  _Divider({this.doubleLine = false});
}

class _Spacer extends _ReceiptElement {
  final double height;
  _Spacer(this.height);
}

class _TextLine extends _ReceiptElement {
  final String text;
  final double? fontSize;
  final bool bold;
  final bool italic;
  final bool underline;
  final TextAlign align;
  _TextLine(
    this.text, {
    this.fontSize,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.align = TextAlign.left,
  });
}

class _KeyValueLine extends _ReceiptElement {
  final String left;
  final String right;
  final bool bold;
  final bool large;
  _KeyValueLine(
    this.left,
    this.right, {
    this.bold = false,
    this.large = false,
  });
}

class _ItemRowLine extends _ReceiptElement {
  final String col1;
  final String col2;
  final String col3;
  final String col4;
  final bool bold;
  _ItemRowLine({
    required this.col1,
    required this.col2,
    required this.col3,
    required this.col4,
    this.bold = false,
  });
}

sealed class _MeasuredItem {
  final double y;
  _MeasuredItem({required this.y});
}

class _MeasuredDivider extends _MeasuredItem {
  final bool doubleLine;
  _MeasuredDivider({required super.y, required this.doubleLine});
}

class _MeasuredSingle extends _MeasuredItem {
  final TextPainter painter;
  _MeasuredSingle({required super.y, required this.painter});
}

class _MeasuredPair extends _MeasuredItem {
  final TextPainter left;
  final TextPainter right;
  _MeasuredPair({required super.y, required this.left, required this.right});
}

class _MeasuredRow4 extends _MeasuredItem {
  final TextPainter c1;
  final TextPainter c2;
  final TextPainter c3;
  final TextPainter c4;
  _MeasuredRow4({
    required super.y,
    required this.c1,
    required this.c2,
    required this.c3,
    required this.c4,
  });
}
