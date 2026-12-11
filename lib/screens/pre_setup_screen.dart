import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/shop_settings.dart';
import '../providers/app_state.dart';
import '../services/thermal_printer_service.dart';
import '../widgets/license_gate.dart';

class PreSetupScreen extends StatefulWidget {
  final bool openedFromSettings;

  const PreSetupScreen({
    super.key,
    this.openedFromSettings = false,
  });

  @override
  State<PreSetupScreen> createState() => _PreSetupScreenState();
}

class _PreSetupScreenState extends State<PreSetupScreen> {
  final _picker = ImagePicker();

  late TextEditingController _shopSiCtrl;
  late TextEditingController _shopEnCtrl;
  late TextEditingController _addressCtrl;
  late List<TextEditingController> _phoneCtrls;
  late TextEditingController _ipCtrl;
  late TextEditingController _portCtrl;
  late PrinterConnectionType _printerType;
  String _btName = '';
  String _btAddress = '';
  String _usbName = '';
  int _usbVendorId = 0;
  int _usbProductId = 0;
  String? _companyLogoPath;
  String? _thermalHeaderPath;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      final settings = context.read<AppState>().settings;
      _shopSiCtrl = TextEditingController(text: settings.shopNameSi);
      _shopEnCtrl = TextEditingController(text: settings.shopNameEn);
      _addressCtrl = TextEditingController(text: settings.address);
      _phoneCtrls = settings.phones.isNotEmpty
          ? settings.phones.map((p) => TextEditingController(text: p)).toList()
          : [TextEditingController()];
      _ipCtrl = TextEditingController(text: settings.printerIp);
      _portCtrl = TextEditingController(text: settings.printerPort.toString());
      _printerType = settings.printerType;
      _btName = settings.bluetoothPrinterName;
      _btAddress = settings.bluetoothPrinterAddress;
      _usbName = settings.usbPrinterName;
      _usbVendorId = settings.usbVendorId;
      _usbProductId = settings.usbProductId;
      _companyLogoPath = settings.companyLogoPath;
      _thermalHeaderPath = settings.thermalHeaderPath;
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _shopSiCtrl.dispose();
    _shopEnCtrl.dispose();
    _addressCtrl.dispose();
    for (final c in _phoneCtrls) {
      c.dispose();
    }
    _ipCtrl.dispose();
    _portCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage({required bool isThermalHeader}) async {
    final state = context.read<AppState>();
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final savedPath = await state.saveBrandingImage(
      sourcePath: picked.path,
      targetName: isThermalHeader ? 'thermal_header' : 'company_logo',
    );
    if (!mounted) return;
    setState(() {
      if (isThermalHeader) {
        _thermalHeaderPath = savedPath;
      } else {
        _companyLogoPath = savedPath;
      }
    });
  }

  Future<void> _selectBluetoothDevice() async {
    final s = context.read<AppState>().strings;
    try {
      final devices =
          await ThermalPrinterService().getPairedBluetoothDevices();
      if (!mounted) return;
      if (devices.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.noPairedBluetooth)),
        );
        return;
      }
      final picked = await showDialog<PairedBluetoothDevice>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(s.selectBluetoothPrinter),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: devices.length,
              itemBuilder: (_, i) {
                final d = devices[i];
                return ListTile(
                  leading: const Icon(Icons.bluetooth),
                  title: Text(d.name),
                  subtitle: Text(d.address),
                  onTap: () => Navigator.pop(ctx, d),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.cancel),
            ),
          ],
        ),
      );
      if (picked != null && mounted) {
        setState(() {
          _btName = picked.name;
          _btAddress = picked.address;
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future<void> _selectUsbDevice() async {
    final s = context.read<AppState>().strings;
    try {
      final devices = await ThermalPrinterService().getUsbDevices();
      if (!mounted) return;
      if (devices.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.noUsbPrintersFound)),
        );
        return;
      }
      final picked = await showDialog<UsbPrinterDevice>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(s.selectUsbPrinter),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: devices.length,
              itemBuilder: (_, i) {
                final d = devices[i];
                return ListTile(
                  leading: Icon(d.isPrinterClass ? Icons.print : Icons.usb),
                  title: Text(d.name),
                  subtitle: Text(d.idLabel),
                  onTap: () => Navigator.pop(ctx, d),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.cancel),
            ),
          ],
        ),
      );
      if (picked != null && mounted) {
        setState(() {
          _usbName = picked.name;
          _usbVendorId = picked.vendorId;
          _usbProductId = picked.productId;
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future<void> _finishSetup({required bool saveInputs}) async {
    final state = context.read<AppState>();
    if (saveInputs) {
      final rawPhones = _phoneCtrls
          .map((c) => c.text.trim())
          .where((p) => p.isNotEmpty)
          .toList();
      final phones = state.isFullAccess ? rawPhones : rawPhones.take(1).toList();
      final port = int.tryParse(_portCtrl.text.trim()) ?? 9100;
      await state.updateSettings(state.settings.copyWith(
        shopNameSi: _shopSiCtrl.text.trim().isNotEmpty
            ? _shopSiCtrl.text.trim()
            : state.settings.shopNameSi,
        shopNameEn: _shopEnCtrl.text.trim().isNotEmpty
            ? _shopEnCtrl.text.trim()
            : state.settings.shopNameEn,
        address: _addressCtrl.text.trim(),
        phones: phones.isNotEmpty ? phones : state.settings.phones,
        companyLogoPath: _companyLogoPath,
        clearCompanyLogo: _companyLogoPath == null,
        thermalHeaderPath: _thermalHeaderPath,
        clearThermalHeader: _thermalHeaderPath == null,
        printerType: _printerType,
        printerIp: _ipCtrl.text.trim(),
        printerPort: port,
        bluetoothPrinterName: _btName,
        bluetoothPrinterAddress: _btAddress,
        usbPrinterName: _usbName,
        usbVendorId: _usbVendorId,
        usbProductId: _usbProductId,
        setupCompleted: true,
      ));
    } else {
      await state.updateSettings(state.settings.copyWith(setupCompleted: true));
    }

    if (widget.openedFromSettings && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;
    final settings = state.settings;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.preSetupTitle),
        automaticallyImplyLeading: widget.openedFromSettings,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: ActionChip(
              label: Text(settings.language == AppLanguage.si ? 'EN' : 'සිං'),
              avatar: const Icon(Icons.translate, size: 16),
              onPressed: () => state.toggleLanguage(),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            s.preSetupSubtitle,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),

          // Logos
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.brandingAssets,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  _logoRow(
                    title: s.companyLogo,
                    path: _companyLogoPath,
                    uploadLabel: s.uploadImage,
                    onPick: () => _pickImage(isThermalHeader: false),
                  ),
                  const Divider(height: 20),
                  _logoRow(
                    title: s.thermalHeaderImage,
                    path: _thermalHeaderPath,
                    uploadLabel: s.uploadImage,
                    onPick: () => _pickImage(isThermalHeader: true),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Shop Details
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.shopProfile,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _shopSiCtrl,
                    decoration: InputDecoration(
                      labelText: s.t('කඩේ නම (සිංහල)', 'Shop Name (Sinhala)'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _shopEnCtrl,
                    decoration: InputDecoration(
                      labelText: s.t('කඩේ නම (English)', 'Shop Name (English)'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _addressCtrl,
                    decoration: InputDecoration(
                      labelText: s.shopAddress,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        state.isFullAccess ? s.phoneNumbers : s.phone,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          if (state.isFreeTier) {
                            showFullAccessRequiredDialog(
                              context,
                              featureName: s.phoneNumbers,
                            );
                            return;
                          }
                          setState(() => _phoneCtrls.add(TextEditingController()));
                        },
                        icon: Icon(
                          state.isFreeTier ? Icons.lock_outline : Icons.add_call,
                          size: 18,
                        ),
                        label: Text(s.addPhoneNumber),
                      ),
                    ],
                  ),
                  if (state.isFreeTier)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        s.singlePhoneOnlyFree,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ...List.generate(
                      state.isFullAccess ? _phoneCtrls.length : 1, (i) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _phoneCtrls[i],
                              keyboardType: TextInputType.phone,
                              decoration: InputDecoration(
                                labelText: state.isFullAccess
                                    ? '${s.phone} ${i + 1}'
                                    : s.phone,
                                border: const OutlineInputBorder(),
                              ),
                            ),
                          ),
                          if (state.isFullAccess && _phoneCtrls.length > 1)
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline,
                                  color: Colors.red),
                              onPressed: () {
                                setState(() {
                                  final removed = _phoneCtrls.removeAt(i);
                                  removed.dispose();
                                });
                              },
                            ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Thermal Printer Setup
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.printerSettings,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<PrinterConnectionType>(
                    segments: [
                      ButtonSegment(
                        value: PrinterConnectionType.wifi,
                        label: Text(s.wifiPrinter),
                        icon: const Icon(Icons.wifi),
                      ),
                      ButtonSegment(
                        value: PrinterConnectionType.bluetooth,
                        label: Text(s.bluetoothPrinter),
                        icon: const Icon(Icons.bluetooth),
                      ),
                      ButtonSegment(
                        value: PrinterConnectionType.usb,
                        label: Text(s.usbPrinter),
                        icon: const Icon(Icons.usb),
                      ),
                    ],
                    selected: {_printerType},
                    onSelectionChanged: (sel) {
                      setState(() => _printerType = sel.first);
                    },
                  ),
                  const SizedBox(height: 12),
                  if (_printerType == PrinterConnectionType.wifi)
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _ipCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: s.printerIp,
                              hintText: '192.168.1.100',
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _portCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: s.printerPort,
                              hintText: '9100',
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    )
                  else if (_printerType == PrinterConnectionType.bluetooth)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.bluetooth_connected),
                          title: Text(
                            _btName.isNotEmpty
                                ? _btName
                                : s.t('ප්‍රින්ටරයක් තෝරා නැත',
                                    'No Bluetooth printer selected'),
                          ),
                          subtitle:
                              _btAddress.isNotEmpty ? Text(_btAddress) : null,
                        ),
                        OutlinedButton.icon(
                          onPressed: _selectBluetoothDevice,
                          icon: const Icon(Icons.bluetooth_searching),
                          label: Text(s.selectBluetoothPrinter),
                        ),
                      ],
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.usb),
                          title: Text(
                            _usbName.isNotEmpty
                                ? _usbName
                                : s.t('USB ප්‍රින්ටරයක් තෝරා නැත (ස්වයංක්‍රීය)',
                                    'No USB printer selected (Auto-detect)'),
                          ),
                          subtitle: _usbVendorId > 0
                              ? Text(
                                  'VID:${_usbVendorId.toRadixString(16).padLeft(4, '0').toUpperCase()} '
                                  'PID:${_usbProductId.toRadixString(16).padLeft(4, '0').toUpperCase()}',
                                )
                              : null,
                        ),
                        OutlinedButton.icon(
                          onPressed: _selectUsbDevice,
                          icon: const Icon(Icons.usb_rounded),
                          label: Text(s.selectUsbPrinter),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: () => _finishSetup(saveInputs: true),
            icon: const Icon(Icons.check_circle_outline),
            label: Text(s.saveAndStart),
          ),
          if (!widget.openedFromSettings) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => _finishSetup(saveInputs: false),
              child: Text(s.skipForNow),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _logoRow({
    required String title,
    required String? path,
    required String uploadLabel,
    required VoidCallback onPick,
  }) {
    final exists = path != null && File(path).existsSync();
    return Row(
      children: [
        Container(
          width: 68,
          height: 52,
          decoration: BoxDecoration(
            color: Colors.grey.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          clipBehavior: Clip.antiAlias,
          child: exists
              ? Image.file(File(path), fit: BoxFit.contain)
              : const Icon(Icons.image_outlined, color: Colors.grey),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              FilledButton.tonalIcon(
                onPressed: onPick,
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: Text(uploadLabel),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
