import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/shop_settings.dart';
import '../providers/app_state.dart';
import '../services/pdf_report_service.dart';
import '../services/receipt_renderer.dart';
import '../services/thermal_printer_service.dart';

class ReceiptPreviewDialog extends StatefulWidget {
  final RenderedReceipt rendered;
  final String title;

  const ReceiptPreviewDialog({
    super.key,
    required this.rendered,
    required this.title,
  });

  static Future<void> show(
    BuildContext context, {
    required RenderedReceipt rendered,
    required String title,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => ReceiptPreviewDialog(
        rendered: rendered,
        title: title,
      ),
    );
  }

  @override
  State<ReceiptPreviewDialog> createState() => _ReceiptPreviewDialogState();
}

class _ReceiptPreviewDialogState extends State<ReceiptPreviewDialog> {
  final _printer = ThermalPrinterService();
  bool _printing = false;
  String? _statusMessage;
  bool _isError = false;

  Future<void> _handlePrint() async {
    final state = context.read<AppState>();
    final settings = state.settings;
    final s = state.strings;

    setState(() {
      _printing = true;
      _statusMessage = null;
      _isError = false;
    });

    try {
      await _printer.printUsingSettings(
        settings: settings,
        escPosBytes: widget.rendered.escPosBytes,
      );
      if (!mounted) return;
      final target = switch (settings.printerType) {
        PrinterConnectionType.bluetooth =>
          settings.bluetoothPrinterName.isNotEmpty
              ? settings.bluetoothPrinterName
              : settings.bluetoothPrinterAddress,
        PrinterConnectionType.usb =>
          settings.usbPrinterName.isNotEmpty
              ? settings.usbPrinterName
              : 'USB Printer',
        PrinterConnectionType.wifi => settings.printerIp,
      };
      setState(() {
        _printing = false;
        _isError = false;
        _statusMessage = s.t(
          'ප්‍රින්ටරයට සාර්ථකව යවන ලදී ($target)',
          'Sent to printer ($target)',
        );
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _printing = false;
        _isError = true;
        _statusMessage = s.t(
          'මුද්‍රණ දෝෂය: $e',
          'Print failed: $e',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>().strings;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 720),
        child: Column(
          children: [
            AppBar(
              title: Text(widget.title),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            Expanded(
              child: Container(
                color: Colors.grey.shade200,
                width: double.infinity,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Image.memory(
                        widget.rendered.previewPngBytes,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_statusMessage != null)
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: _isError ? Colors.red.shade50 : Colors.green.shade50,
                child: Text(
                  _statusMessage!,
                  style: TextStyle(
                    color:
                        _isError ? Colors.red.shade800 : Colors.green.shade800,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => PdfReportService.shareImageReceiptAsPng(
                            receiptPngBytes:
                                widget.rendered.effectiveSharePngBytes,
                            title: widget.title.replaceAll('#', ''),
                          ),
                          icon: const Icon(Icons.image_outlined, size: 18),
                          label: Text(s.t('PNG බෙදාගන්න', 'Share PNG')),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => PdfReportService.shareImageReceiptAsPdf(
                            receiptPngBytes:
                                widget.rendered.effectiveSharePngBytes,
                            title: widget.title.replaceAll('#', ''),
                          ),
                          icon: const Icon(Icons.picture_as_pdf, size: 18),
                          label: Text(s.t('PDF බෙදාගන්න', 'Share PDF')),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _printing ? null : _handlePrint,
                      icon: _printing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.print),
                      label: Text(s.printReceipt),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
