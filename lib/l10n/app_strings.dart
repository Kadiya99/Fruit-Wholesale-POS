enum AppLanguage { si, en }

class AppStrings {
  final AppLanguage language;

  const AppStrings(this.language);

  bool get isSi => language == AppLanguage.si;

  String t(String si, String en) => isSi ? si : en;

  // App & Navigation
  String get appTitle => t('පළතුරු හෝල්සේල් POS', 'Fruit Wholesale POS');
  String get navDashboard => t('මුල් පිටුව', 'Dashboard');
  String get navPos => t('බිල්පත් (POS)', 'POS Billing');
  String get navVendors => t('වෙන්ඩර්වරු', 'Vendors');
  String get navCustomers => t('ගැනුම්කරුවන්', 'Customers');
  String get navReports => t('වාර්තා', 'Reports');
  String get navSettings => t('සැකසුම්', 'Settings');

  // Common Actions & Labels
  String get save => t('සුරකින්න', 'Save');
  String get cancel => t('අවලංගු කරන්න', 'Cancel');
  String get delete => t('මකන්න', 'Delete');
  String get edit => t('සංස්කරණය', 'Edit');
  String get add => t('එකතු කරන්න', 'Add');
  String get search => t('සොයන්න...', 'Search...');
  String get printReceipt => t('මුද්‍රණය කරන්න', 'Print Receipt');
  String get previewReceipt => t('බිල්පත බලන්න', 'Preview Receipt');
  String get sharePdf => t('PDF බෙදාගන්න', 'Share PDF');
  String get close => t('වසන්න', 'Close');
  String get confirm => t('තහවුරු කරන්න', 'Confirm');
  String get date => t('දිනය', 'Date');
  String get time => t('වේලාව', 'Time');
  String get notes => t('සටහන්', 'Notes');
  String get phone => t('දුරකථන අංකය', 'Phone Number');
  String get name => t('නම', 'Name');
  String get total => t('මුළු එකතුව', 'Total');
  String get amount => t('මුදල', 'Amount');
  String get currency => 'Rs.';
  String get kg => 'Kg';
  String get crates => t('කූඩ/පෙට්ටි', 'Crates/Boxes');
  String get noData => t('දත්ත නොමැත', 'No records found');

  // Dashboard
  String get todaySales => t('අද මුළු විකුණුම්', "Today's Sales");
  String get todayCommission => t('අද කොමිස් ආදායම (10%)', "Today's Commission (10%)");
  String get cashInHand => t('අතේ ඇති මුදල්', 'Cash in Hand');
  String get totalOutstanding => t('මුළු ණය ඉතිරිය', 'Total Credit Outstanding');
  String get activeBatches => t('සක්‍රීය තොග (Batches)', 'Active Batches');
  String get quickActions => t('ක්ෂණික ක්‍රියා', 'Quick Actions');
  String get newSale => t('නව බිලක්', 'New Bill');
  String get stockIn => t('බඩු භාරගැනීම', 'Stock In');
  String get settleCredit => t('ණය පියවීම', 'Settle Credit');
  String get vendorSettlement => t('වෙන්ඩර් ගිණුම් පියවීම', 'Vendor Settlement');
  String get recentBills => t('මෑත බිල්පත්', 'Recent Bills');

  // Vendors & Batches
  String get vendorsTitle => t('වෙන්ඩර් සහ තොග කළමනාකරණය', 'Vendors & Stock Management');
  String get addVendor => t('නව වෙන්ඩර් කෙනෙක්', 'Add Vendor');
  String get editVendor => t('වෙන්ඩර් සංස්කරණය', 'Edit Vendor');
  String get villageArea => t('ගම / ප්‍රදේශය', 'Village / Area');
  String get vendorBatches => t('තොග (Stocks)', 'Stocks');
  String get addBatch => t('බඩු භාරගැනීම (Stock In)', 'Stock In / New Lot');
  String get batchCode => t('තොග කේතය (Batch ID)', 'Batch ID / Lot No');
  String get fruitType => t('පළතුරු වර්ගය', 'Fruit Type');
  String get initialWeight => t('ලැබුණු බර (Kg)', 'Initial Weight (Kg)');
  String get remainingWeight => t('ඉතිරි බර (Kg)', 'Remaining (Kg)');
  String get crateCount => t('කූඩ / පෙට්ටි ගණන', 'Crates / Boxes');
  String get grossSales => t('මුළු විකුණුම්', 'Gross Sales');
  String get commission10 => t('කොමිස් (10%)', 'Commission (10%)');
  String get vendorPayable90 => t('වෙන්ඩර් හිමිකම (90%)', 'Vendor Share (90%)');
  String get laborFee => t('කම්කරු කුලී', 'Labor Charge');
  String get transportFee => t('වෙනත් ගාස්තු', 'Other Charge');
  String get netPayable => t('ගෙවිය යුතු ශුද්ධ මුදල', 'Net Payable');
  String get settled => t('පියවා ඇත', 'Settled');
  String get unsettled => t('පියවා නැත', 'Unsettled');
  String get settleVendorNow => t('වෙන්ඩර් ගිණුම පියවන්න', 'Settle Vendor Account');
  String get settlementHistory => t('ගිණුම් පියවීම් ඉතිහාසය', 'Settlement History');

  // POS Billing
  String get posTitle => t('බිල්පත් නිකුත් කිරීම (POS)', 'POS Billing');
  String get selectBatch => t('තොගය (Batch) තෝරන්න', 'Select Vendor Batch');
  String get unitPrice => t('1kg මිල (Rs.)', 'Price per Kg (Rs.)');
  String get weightKg => t('බර (Kg)', 'Weight (Kg)');
  String get addToBill => t('බිලට එක් කරන්න', 'Add to Bill');
  String get billItems => t('බිල් අයිතම', 'Bill Items');
  String get paymentMode => t('ගෙවීම් ක්‍රමය', 'Payment Mode');
  String get payCash => t('අත්පිට මුදලට (Cash)', 'On Cash');
  String get payCredit => t('ණයට (Credit)', 'Credit');
  String get payPartial => t('කොටසක් ගෙවීම (Partial)', 'Partial Payment');
  String get payBank => t('බැංකු ගෙවීම (Bank)', 'Bank Transfer');
  String get cash => t('මුදල් (Cash)', 'Cash');
  String get bank => t('බැංකු (Bank)', 'Bank');
  String get selectCustomer => t('ගැනුම්කරු තෝරන්න', 'Select Customer');
  String get walkInCustomer => t('සාමාන්‍ය ගැනුම්කරු', 'Walk-in Customer');
  String get paidAmount => t('ගෙවූ මුදල', 'Paid Amount');
  String get balanceDue => t('ඉතිරි ණය', 'Balance Due');
  String get completeBill => t('බිල සම්පූර්ණ කරන්න', 'Complete & Save Bill');
  String get completeAndPrint => t('සුරැක මුද්‍රණය කරන්න', 'Save & Print');
  String get insufficientStock => t('තොගයේ ප්‍රමාණවත් බරක් නොමැත', 'Insufficient remaining stock in selected batch');
  String get creditLimitWarning => t('අවවාදයයි: උපරිම ණය සීමාව ඉක්මවා ඇත!', 'Warning: Credit limit exceeded!');

  // Customers & Credit Ledger
  String get customersTitle => t('ගැනුම්කරුවන් සහ ණය පොත', 'Customers & Credit Ledger');
  String get addCustomer => t('නව ගැනුම්කරු', 'Add Customer');
  String get editCustomer => t('ගැනුම්කරු සංස්කරණය', 'Edit Customer');
  String get shopName => t('කඩේ නම', 'Shop Name');
  String get creditLimit => t('උපරිම ණය සීමාව', 'Credit Limit');
  String get outstandingBalance => t('ගෙවීමට ඇති ණය', 'Outstanding Balance');
  String get recordPayment => t('ණය ගෙවීමක් සටහන් කරන්න', 'Record Credit Payment');
  String get paymentHistory => t('ගෙවීම් ඉතිහාසය', 'Payment History');
  String get creditInvoices => t('ණය බිල්පත්', 'Credit Invoices');

  // Reports
  String get reportsTitle => t('වාර්තා සහ විශ්ලේෂණ', 'Reports & Analytics');
  String get dailySalesReport => t('දෛනික අලෙවි වාර්තාව', 'Daily Sales Report');
  String get dailyCommissionReport => t('දෛනික කොමිස් වාර්තාව', 'Daily Commission Report');
  String get vendorStatementReport => t('වෙන්ඩර් වාර්තාව', 'Vendor Statement');
  String get customerOutstandingReport => t('ණය වාර්තාව', 'Customer Outstanding');
  String get cashSales => t('අත්පිට මුදල් විකුණුම්', 'Cash Sales');
  String get creditSales => t('ණයට විකුණුම්', 'Credit Given');
  String get creditCollected => t('ලැබුණු ණය මුදල්', 'Credit Collected');

  // Settings & Branding
  String get settingsTitle => t('සැකසුම් සහ Branding', 'Settings & Branding');
  String get shopProfile => t('වෙළඳසැල් තොරතුරු', 'Shop Profile');
  String get shopAddress => t('ලිපිනය', 'Address');
  String get commissionRate => t('කොමිස් ප්‍රතිශතය (%)', 'Commission Rate (%)');
  String get brandingAssets => t('ලාංඡන සහ පින්තූර (Branding)', 'Branding Assets');
  String get companyLogo => t('Company Logo (App සහ PDF සඳහා)', 'Company Logo (App UI & PDF)');
  String get thermalHeaderImage => t('Thermal Printer Header Image (B&W)', 'Thermal Printer Header Image (B&W)');
  String get uploadImage => t('පින්තූරය තෝරන්න', 'Select Image');
  String get removeImage => t('ඉවත් කරන්න', 'Remove');
  String get printerSettings => t('Wi-Fi Thermal Printer සැකසුම්', 'Wi-Fi Thermal Printer Settings');
  String get printerIp => t('Printer Static IP ලිපිනය', 'Printer Static IP Address');
  String get printerPort => t('Port අංකය', 'Port Number');
  String get paperWidth => t('කඩදාසි ප්‍රමාණය', 'Paper Width');
  String get testPrint => t('පරීක්ෂණ මුද්‍රණය (Test Print)', 'Test Print');
  String get languageSetting => t('භාෂාව (Language)', 'Language');
  String get backupRestore => t('දත්ත Backup සහ Restore (JSON)', 'Offline JSON Backup & Restore');
  String get exportBackup => t('JSON Backup ලබාගන්න', 'Export JSON Backup');
  String get importBackup => t('JSON Backup Restore කරන්න', 'Import JSON Backup');

  // Receipt Strings
  String get rcBillNo => t('බිල් අංකය', 'Bill No');
  String get rcCustomer => t('ගැනුම්කරු', 'Customer');
  String get rcItem => t('අයිතමය', 'Item');
  String get rcWeight => t('බර(Kg)', 'Wt(Kg)');
  String get rcPrice => t('මිල', 'Price');
  String get rcTotal => t('එකතුව', 'Total');
  String get rcGrandTotal => t('මුළු එකතුව (Total)', 'Grand Total');
  String get rcPaid => t('ගෙවූ මුදල (Paid)', 'Paid Amount');
  String get rcBalance => t('ඉතිරි ණය (Balance)', 'Balance Due');
  String get rcPaymentMethod => t('ගෙවීම් ක්‍රමය', 'Payment Mode');
  String get rcThankYou => t('ස්තූතියි! නැවත එන්න.', 'Thank you! Come again.');
  String get rcCreditPaymentTitle => t('ණය ගෙවීමේ රිසිට්පත', 'CREDIT PAYMENT RECEIPT');
  String get rcPrevBalance => t('පෙර ණය ඉතිරිය', 'Previous Balance');
  String get rcNewBalance => t('නව ණය ඉතිරිය', 'Remaining Balance');
  String get rcVendorSettlementTitle => t('වෙන්ඩර් ගිණුම් පියවීමේ වාර්තාව', 'VENDOR SETTLEMENT RECEIPT');
  String get rcVendor => t('වෙන්ඩර්', 'Vendor');
  String get rcCommission => t('කොමිස්', 'Commission');
  String get rcSoldItems => t('විකුණූ අයිතම', 'Sold Items');
  String get rcReturns => t('ආපසු භාරගැනීම්', 'Returns');

  // Fruit Catalog Management
  String get manageFruitList => t('පළතුරු ලැයිස්තුව සංස්කරණය', 'Edit Fruit List');
  String get addFruit => t('නව පළතුරක් එක් කරන්න', 'Add Fruit');
  String get editFruit => t('පළතුර සංස්කරණය', 'Edit Fruit');
  String get fruitNameLabel => t('පළතුරු නම', 'Fruit Name');
  String get deleteFruitConfirm => t('මෙම පළතුර ලැයිස්තුවෙන් ඉවත් කරන්නද?', 'Remove this fruit from the list?');

  // Bill Header / Logo / Footer / Multiple Phones
  String get thermalLogoSize => t('බිල්පතේ Logo ප්‍රමාණය', 'Bill Logo Size');
  String get showShopDetailsOnBill => t('බිල්පතේ කඩේ නම, ලිපිනය සහ දුරකථන පෙන්වන්න', 'Show Shop Name, Address & Phones on Bill');
  String get phoneNumbers => t('දුරකථන අංක (බහු අංක)', 'Phone Numbers (Multiple)');
  String get addPhoneNumber => t('දුරකථන අංකයක් එක් කරන්න', 'Add Phone Number');
  String get receiptFooterSettings => t('බිල්පත් පාදක සටහන (Footer)', 'Receipt Footer (Both Languages)');
  String get footerSinhala => t('පාදක සටහන (සිංහල)', 'Receipt Footer (Sinhala)');
  String get footerEnglish => t('පාදක සටහන (English)', 'Receipt Footer (English)');
  String get rcTel => t('දු.ක', 'Tel');

  // Return Item Feature
  String get returnItem => t('භාණ්ඩ ආපසු භාරගැනීම', 'Return Item');
  String get returnsTitle => t('ආපසු භාරගත් භාණ්ඩ (Returns)', 'Item Returns');
  String get selectBillToReturn => t('ආපසු භාරගැනීමට බිල්පත තෝරන්න', 'Select Bill to Return');
  String get returnWeightKg => t('ආපසු බර (Kg)', 'Return Weight (Kg)');
  String get returnCrates => t('ආපසු කූඩ ගණන', 'Return Crates');
  String get returnReason => t('හේතුව (උදා: නරක් වී ඇත)', 'Reason (e.g. Damaged / Spoiled)');
  String get refundMode => t('මුදල් ආපසු දෙන ක්‍රමය', 'Refund Mode');
  String get refundCash => t('මුදල් ආපසු දීම (Cash Refund)', 'Cash Refund');
  String get refundReduceCredit => t('ණය ගිණුමෙන් අඩු කිරීම', 'Deduct from Credit');
  String get restockBatch => t('තොගයට (Batch) නැවත එකතු කරන්න', 'Add back to Batch stock');
  String get rcReturnTitle => t('භාණ්ඩ ආපසු භාරගැනීමේ රිසිට්පත', 'ITEM RETURN RECEIPT');
  String get rcReturnNo => t('ආපසු අංකය', 'Return No');
  String get rcOriginalBill => t('මුල් බිල් අංකය', 'Original Bill');
  String get rcRefundAmount => t('ආපසු මුදල', 'Refund Amount');
  String get returnHistory => t('ආපසු භාරගැනීම් ඉතිහාසය', 'Return History');
  String get todayReturns => t('අද ආපසු භාරගැනීම්', "Today's Returns");

  // App Lock Feature
  String get appLockTitle => t('App Lock (PIN ආරක්ෂාව)', 'App Lock (PIN Security)');
  String get enableAppLock => t('App Lock සක්‍රීය කරන්න', 'Enable PIN App Lock');
  String get lockOnBackground => t('App එක වසා නැවත විවෘත කරන විට Lock කරන්න', 'Lock when returning from background');
  String get changePin => t('PIN අංකය වෙනස් කරන්න', 'Change PIN');
  String get setPin => t('නව PIN අංකයක් සකසන්න', 'Set 4-Digit PIN');
  String get enterPin => t('PIN අංකය ඇතුළත් කරන්න', 'Enter PIN to Unlock');
  String get confirmPin => t('PIN අංකය නැවත ඇතුළත් කරන්න', 'Confirm 4-Digit PIN');
  String get wrongPin => t('වැරදි PIN අංකයකි. නැවත උත්සාහ කරන්න.', 'Incorrect PIN. Please try again.');
  String get pinMismatch => t('PIN අංක දෙක නොගැලපේ', 'PINs do not match');
  String get pinSaved => t('PIN අංකය සුරැකිණි', 'PIN saved');
  String get lockNow => t('App එක Lock කරන්න', 'Lock App');

  // Theme (Day / Night) & Stock Units / Edit Stock / Search
  String get themeModeTitle => t('තේමාව (දිවා / රාත්‍රී)', 'Theme Mode (Day / Night)');
  String get dayMode => t('දිවා (Day)', 'Day Mode');
  String get nightMode => t('රාත්‍රී (Night)', 'Night Mode');
  String get stockUnitLabel => t('තොග ඒකකය (KG / පෙට්ටි)', 'Stock Unit');
  String get unitKg => 'KG';
  String get unitBoxes => t('පෙට්ටි / Boxes', 'Boxes');
  String get quantityLabel => t('ප්‍රමාණය', 'Quantity');
  String get boxesQtyLabel => t('පෙට්ටි / කූඩ ගණන', 'Boxes Count');
  String get pricePerBox => t('පෙට්ටියක මිල (Rs.)', 'Price per Box (Rs.)');
  String get editStock => t('තොගය සංස්කරණය', 'Edit Stock');
  String get searchVendors => t('වෙන්ඩර් නම, ගම හෝ දුරකථනයෙන් සොයන්න...', 'Search vendor by name, address, or phone...');
  String get rcQtyHeader => t('ප්‍රමාණය', 'Qty');

  // v1.0.3 additions
  String get fruitNameSi => t('පළතුරු නම (සිංහල)', 'Fruit Name (Sinhala)');
  String get fruitNameEn => t('පළතුරු නම (English)', 'Fruit Name (English)');
  String get priceBasis => t('මිල ගණනය කරන ක්‍රමය', 'Price By');
  String get priceByKg => t('1kg මිලට (KG)', 'Per KG');
  String get priceByBox => t('පෙට්ටියක මිලට (Box)', 'Per Box');
  String get optionalWeightKg => t('බර (Kg) - විකල්ප', 'Weight (Kg) - Optional');
  String get rcSubtotal => t('අයිතම එකතුව', 'Items Subtotal');
  String get rcBoxesPurchased => t('මිලදී ගත් පෙට්ටි ගණන', 'Boxes Purchased');
  String get rcBoxesSold => t('විකුණූ පෙට්ටි ගණන', 'Boxes Sold');
  String get additionalCharges => t('අමතර ගාස්තු (විකල්ප)', 'Additional Charges (Optional)');

  // v1.0.5 additions
  String get searchCustomers => t('ගැනුම්කරු නම, කඩේ නම හෝ දුරකථනයෙන් සොයන්න...', 'Search customer by name, shop, or phone...');
  String get footerStyle => t('පාදක අකුරු විලාසය (Footer Style)', 'Footer Font Style');
  String get fontSize => t('අකුරු ප්‍රමාණය', 'Font Size');
  String get previewBeforePrint => t('මුද්‍රණයට පෙර බලන්න (Test Preview)', 'Preview Test Before Print');
  String get printContrast => t('මුද්‍රණ තදබව (Print Contrast)', 'Print Contrast');
  String get lightContrast => t('ලා (Light)', 'Light');
  String get darkContrast => t('තද (Dark)', 'Dark');
  String get quickPayments => t('ක්ෂණික ගෙවීම්', 'Quick Payments');
  String get laborPayment => t('වෙනත් ගෙවීම්', 'Other Payments');
  String get extraCreditPaid => t('ණය පියවීම', 'Settle Credit');
  String get workerName => t('විස්තරය / ගෙවූ පුද්ගලයා', 'Description / Payee');
  String get laborPaymentsToday => t('අද වෙනත් ගෙවීම්', "Today's Other Payments");
  String get autoRefreshTitle => t('ස්වයංක්‍රීය යාවත්කාලීන කාලය (Auto Refresh)', 'Auto Refresh Interval');
  String get off => t('අක්‍රීයයි (Off)', 'Off');
  String get preSetupTitle => t('මූලික සැකසුම (Quick Shop Setup)', 'Welcome — Initial Shop Setup');
  String get preSetupSubtitle => t('ඔබේ කඩේ තොරතුරු, Logo සහ ප්‍රින්ටරය සකසා ආරම්භ කරන්න.', 'Configure your shop details, logo, and thermal printer to get started.');
  String get saveAndStart => t('සුරැක POS ආරම්භ කරන්න', 'Save & Start POS');
  String get skipForNow => t('දැනට මඟහරින්න', 'Skip for now');
  String get runPreSetup => t('මූලික සැකසුම නැවත විවෘත කරන්න', 'Re-open Initial Setup Wizard');
  String get printerConnectionType => t('ප්‍රින්ටර් සම්බන්ධතා වර්ගය', 'Printer Connection Type');
  String get wifiPrinter => t('Wi-Fi', 'Wi-Fi');
  String get bluetoothPrinter => t('Bluetooth', 'Bluetooth');
  String get usbPrinter => t('USB', 'USB');
  String get selectBluetoothPrinter => t('Bluetooth ප්‍රින්ටරය තෝරන්න', 'Select Paired Bluetooth Printer');
  String get noPairedBluetooth => t('Pair කළ Bluetooth ප්‍රින්ටර් හමු නොවීය. Android Settings වලින් පළමුව Pair කරන්න.', 'No paired Bluetooth devices found. Pair your printer in Android Bluetooth Settings first.');
  String get selectUsbPrinter => t('USB ප්‍රින්ටරය තෝරන්න', 'Select USB Printer');
  String get noUsbPrintersFound => t('USB ප්‍රින්ටරයක් සම්බන්ධ කර නැත. USB OTG කේබලය හරහා ප්‍රින්ටරය සම්බන්ධ කර නැවත උත්සාහ කරන්න.', 'No USB printers found. Connect your thermal printer via USB OTG cable and try again.');

  // v1.1.0 Licensing, Phone Sign-In, Cloud Sync & Google Drive
  String get phoneSignInTitle => t('දුරකථන අංකයෙන් පිවිසෙන්න', 'Phone Sign-In & License');
  String get phoneSignInSubtitle => t('ඔබේ දුරකථන අංකය ඇතුළත් කර ආරම්භ කරන්න. සම්පූර්ණ ප්‍රවේශය (Full Access) සඳහා බලපත්‍ර යතුර ඇතුළත් කරන්න.', 'Enter your phone number to get started. Enter an annual license key to unlock Full Access, or leave it empty for Free Tier.');
  String get yourPhoneNumber => t('ඔබේ දුරකථන අංකය', 'Your Phone Number');
  String get enterValidPhone => t('කරුණාකර වලංගු දුරකථන අංකයක් ඇතුළත් කරන්න', 'Please enter a valid phone number');
  String get deviceIdLabel => t('උපාංග හැඳුනුම්පත (Device ID)', 'Unique Device ID');
  String get copyDeviceId => t('පිටපත් කරන්න', 'Copy ID');
  String get deviceIdCopied => t('Device ID පිටපත් කරන ලදී', 'Device ID copied to clipboard');
  String get smsInstructionsTitle => t('වාර්ෂික බලපත්‍ර යතුර ලබා ගන්නා ආකාරය', 'How to Get Your Annual License Key');
  String get smsInstructionsBody => t('වාර්ෂික බලපත්‍ර යතුරක් (දින 365) ලබා ගැනීම සඳහා ඉහත Device ID එක +94750750651 අංකයට SMS මගින් එවන්න.', 'Send the Device ID above via SMS to +94750750651 to receive your 365-day annual license key.');
  String get sendSmsNow => t('+94750750651 ට SMS යවන්න', 'Send SMS to +94750750651');
  String get licenseKeyLabel => t('බලපත්‍ර යතුර (විකල්ප - Free Tier සඳහා හිස්ව තබන්න)', 'License Key (Optional — leave empty for Free Tier)');
  String get licenseKeyHint => 'YYYYMMDD-XXXXXXXXXXXXXXXX';
  String get continueBtn => t('ඉදිරියට යන්න (Continue)', 'Continue');
  String get continueFreeTierHint => t('බලපත්‍ර යතුර හිස්ව තබා Continue එබීමෙන් Free Tier මාදිලියෙන් භාවිතා කළ හැක.', 'Leave License Key empty and tap Continue to use Free Tier mode.');
  String get invalidLicenseKey => t('වලංගු නොවන බලපත්‍ර යතුරකි. Device ID සහ යතුර පරීක්ෂා කරන්න.', 'Invalid license key for this device. Please check your key and try again.');
  String get expiredLicenseKey => t('මෙම බලපත්‍ර යතුර කල් ඉකුත් වී ඇත. අලුත් කිරීම සඳහා +94750750651 ට SMS එවන්න.', 'This license key has expired. Send your Device ID via SMS to +94750750651 to renew.');
  String get fullAccessUnlocked => t('Full Access (දින 365) සාර්ථකව සක්‍රීය විය!', 'Full Access unlocked successfully!');
  String get freeTierMode => t('Free Tier', 'Free Tier');
  String get fullAccessMode => t('Full Access', 'Full Access');
  String get licenseExpiredBadge => t('බලපත්‍රය කල් ඉකුත් වී ඇත', 'License Expired');
  String get validUntil => t('වලංගු දිනය', 'Valid until');
  String get daysRemaining => t('දින ඉතිරියි', 'days left');
  String get accountAndLicense => t('ගිණුම සහ බලපත්‍රය (Account & License)', 'Account & License');
  String get activateLicense => t('බලපත්‍ර යතුර ඇතුළත් කරන්න / Upgrade', 'Activate / Upgrade License');
  String get fullAccessRequiredTitle => t('Full Access අවශ්‍යයි', 'Full Access Required');
  String get fullAccessRequiredDesc => t('මෙම විශේෂාංගය Full Access සඳහා පමණි. +94750750651 ට ඔබේ Device ID එක SMS කර වාර්ෂික බලපත්‍ර යතුර ලබාගන්න.', 'This feature is available in Full Access only. Send your Device ID via SMS to +94750750651 to get an annual license key.');
  String get upgradeNow => t('Full Access සක්‍රීය කරන්න', 'Activate Full Access');
  String get singlePhoneOnlyFree => t('Free Tier: එක් දුරකථන අංකයක් පමණි', 'Free Tier: Single phone number only');
  String get onlineBackupsTitle => t('Online Backups & Cloud Sync (Firebase / Google Drive)', 'Online Backups & Cloud Sync');
  String get firebaseSyncTitle => t('Google Firebase Online Sync', 'Google Firebase Online Sync');
  String get firebaseSyncNow => t('Firebase වෙත Sync කරන්න', 'Sync to Firebase');
  String get firebaseRestore => t('Firebase වෙතින් Restore කරන්න', 'Restore from Firebase');
  String get firebaseAutoSync => t('ස්වයංක්‍රීය Firebase Sync (Auto-Sync)', 'Auto-Sync to Firebase');
  String get googleDriveTitle => t('Google Drive Cloud Backup', 'Google Drive Cloud Backup');
  String get googleDriveBackupNow => t('Google Drive වෙත Backup', 'Backup to Google Drive');
  String get googleDriveRestore => t('Google Drive වෙතින් Restore', 'Restore from Google Drive');
  String get googleDriveSignIn => t('Google ගිණුම සම්බන්ධ කරන්න', 'Connect Google Account');
  String get googleDriveSignOut => t('ඉවත් වන්න', 'Sign Out');
  String get lastSyncedLabel => t('අවසන් Sync', 'Last synced');
  String get lastBackupLabel => t('අවසන් Cloud Backup', 'Last cloud backup');
  String get selectCloudBackup => t('Restore කිරීමට Google Drive Backup තෝරන්න', 'Select Google Drive Backup to Restore');
  String get noCloudBackupsFound => t('Google Drive හි Backup ගොනු හමු නොවීය', 'No POS backup files found in Google Drive');
  String get importGoogleServices => t('google-services.json එක් කරන්න', 'Import google-services.json');
  String get cloudSetupInfo => t('Cloud Setup තොරතුරු (SHA-1)', 'Cloud Setup Info (SHA-1)');
  String get firebaseConnected => t('Firebase සම්බන්ධයි', 'Firebase Connected');
  String get firebaseNotConfigured => t('Firebase සකසා නැත', 'Firebase Not Configured');
  String get appLogsTitle => t('පද්ධති ලොග් (App Logs)', 'App Logs & Diagnostics');
  String get appLogsSubtitle => t('Firebase, Google Drive, Printer සහ දෝෂ පරීක්ෂා කරන්න', 'Inspect Firebase, Google Drive, Printer & error logs');
  String get copyLogs => t('පිටපත් කරන්න', 'Copy Logs');
  String get shareLogs => t('ලොග් බෙදාගන්න', 'Share Logs');
  String get clearLogs => t('ලොග් මකන්න', 'Clear Logs');
  String get clearLogsConfirm => t('සියලුම සුරැකි ලොග් මකා දමන්නද?', 'Clear all recorded diagnostic logs?');
  String get logsCopied => t('ලොග් පිටපත් කරන ලදී', 'Logs copied to clipboard');
  String get searchLogsHint => t('ලොග් සොයන්න (Firebase, Drive, Error...)', 'Search logs (Firebase, Drive, Error...)');
  String get logFilterAll => t('සියල්ල', 'All');
  String get logFilterErrors => t('දෝෂ', 'Errors');
  String get logFilterWarnings => t('අවවාද', 'Warnings');
  String get logFilterInfo => t('තොරතුරු', 'Info');
  String get noLogsYet => t('තවම ලොග් සටහන් නොමැත', 'No log entries yet');

  // v1.1.2 additions
  String get vendorStock => t('වෙන්ඩර් තොග', 'Vendor Stock');
  String get purchasedStock => t('මිලදී ගත් තොග', 'Purchased Stock');
  String get selectStockType => t('තොග වර්ගය තෝරන්න', 'Select Stock Type');
  String get purchaseUnitPrice => t('මිලදී ගත් ඒකක මිල (Rs.)', 'Purchase Unit Cost (Rs.)');
  String get purchaseTotalCost => t('මුළු මිලදී ගැනීමේ වියදම', 'Total Purchase Cost');
  String get supplierNameOpt => t('සැපයුම්කරු / විකුණුම්කරු (විකල්ප)', 'Supplier / Seller (Optional)');
  String get purchasedHistoryReport => t('මිලදී ගත් ඉතිහාසය', 'Purchased History');
  String get discount => t('වට්ටම (Discount)', 'Discount');
  String get laborHistory => t('වෙනත් ගෙවීම් ඉතිහාසය', 'Other Payments History');
  String get history => t('ඉතිහාසය', 'History');
  String get printReport => t('වාර්තාව මුද්‍රණය', 'Print Report');
  String get briefHistory => t('කෙටි ඉතිහාසය', 'Brief History');
  String get creditSettledBadge => t('ණය පියවා ඇත', 'Settled');
  String get allDates => t('සියලු දින', 'All Dates');
  String get selectedDateOnly => t('තෝරාගත් දිනය', 'Selected Date');

  // v1.1.3 Auto-Update & Cloud License
  String get checkForUpdates => t('යාවත්කාලීන පරීක්ෂා කරන්න', 'Check for Updates');
  String get updateAvailable => t('නව යාවත්කාලීනයක් ඇත', 'Update Available');
  String get downloadAndInstall => t('බාගත කර ස්ථාපනය කරන්න', 'Download & Install');
  String get upToDateMsg => t('ඔබ දැනටමත් නවතම අනුවාදය භාවිතා කරයි', 'You are already on the latest version');
  String get checkingUpdates => t('යාවත්කාලීන පරීක්ෂා කරමින්...', 'Checking for updates...');
  String get downloadingUpdate => t('යාවත්කාලීනය බාගත කරමින්...', 'Downloading update...');
  String get checkMyLicenseFirebase => t('Firebase හි මගේ බලපත්‍රය පරීක්ෂා කරන්න', 'Check My License in Firebase');
  String get checkingLicenseFirebase => t('Firebase බලපත්‍රය පරීක්ෂා කරමින්...', 'Checking Firebase for your license...');
  String get noCloudLicenseYet => t('තවම බලපත්‍රයක් නිකුත් කර නැත. නිකුත් කළ පසු නැවත පරීක්ෂා කරන්න.', 'No active license issued in Firebase yet. Tap again once issued.');

  // v1.1.4 Themes, Recent Bills Sorting, Drive Folder, Bill Sync Interval & Inline Stock In Add
  String get themeCustomization => t('තේමා වර්ණ සහ බොත්තම් හැඩය', 'Theme Colors & Button Shape');
  String get themeColorLabel => t('තේමා වර්ණය (Theme Color)', 'Theme Accent Color');
  String get customHexColor => t('වර්ණ කේතය (Custom Hex)', 'Custom Hex Color');
  String get buttonShapeLabel => t('බොත්තම් හැඩය (Button Shape)', 'Button Shape');
  String get shapeSquare => t('හතරැස්', 'Square');
  String get shapeSoft => t('මෘදු', 'Soft');
  String get shapeRounded => t('වටකුරු', 'Rounded');
  String get shapePill => t('පෙති (Pill)', 'Pill');
  String get recentBillsLimitTitle => t('මෑත බිල්පත් පෙන්වන ප්‍රමාණය', 'Recent Bills Displayed');
  String get sortBy => t('පෙළගස්වන්න', 'Sort');
  String get sortDate => t('දිනය', 'Date');
  String get sortName => t('නම', 'Name');
  String get sortInvoice => t('බිල් අංකය', 'Invoice');
  String get ascending => t('ආරෝහණ (Asc)', 'Ascending');
  String get descending => t('අවරෝහණ (Desc)', 'Descending');
  String get firebaseBillIntervalTitle => t('ස්වයංක්‍රීය Firebase Sync (බිල්පත් පරතරය)', 'Auto-Sync Every N Bills');
  String get firebaseBillIntervalHint => t('බිල්පත් කීයකට වරක් Firebase යාවත්කාලීන කළ යුතුද', 'Automatically sync to Firebase after issuing this many bills');
  String get billsSuffix => t('බිල්පත්', 'bills');
  String get customLabel => t('වෙනත්', 'Custom');
  String get driveBackupFolderInfo => t('Google Drive ෆෝල්ඩරය: Fruit Wholesale POS Backups', 'Google Drive Folder: Fruit Wholesale POS Backups');
  String get addFruitTypeBtn => t('පළතුරු වර්ගයක් එක් කරන්න', 'Add Fruit Type');

  // v1.1.4_patch_01 AMOLED Theme & Cross-Device Sync
  String get amoledMode => t('AMOLED කළු', 'AMOLED');
  String get crossDeviceSyncTitle => t('බහු-උපාංග සමමුහුර්තකරණය (Cross-Device Sync)', 'Cross-Device Sync (Same Phone)');
  String get crossDeviceSyncSubtitle => t('එකම දුරකථන අංකයෙන් ඇතුළු වූ Android / Windows උපාංග අතර දත්ත ස්වයංක්‍රීයව Sync කරන්න', 'Auto-sync database across Android & Windows devices signed in with the same phone number');
  String get enableCrossDeviceSync => t('Cross-Device Sync සක්‍රීය කරන්න', 'Enable Cross-Device Sync');
  String get mainDeviceBadge => t('ප්‍රධාන උපාංගය (Main Device)', 'Main Device');
  String get secondaryDeviceBadge => t('සම්බන්ධිත උපාංගය (Linked Device)', 'Linked Device');
  String get setAsMainDevice => t('ප්‍රධාන උපාංගය ලෙස සකසන්න', 'Set as Main Device');
  String get syncDevicesNow => t('උපාංග දැන් Sync කරන්න', 'Sync Devices Now');
  String get linkedDevicesLabel => t('සම්බන්ධිත උපාංග', 'Linked Devices');

  // v1.1.4_patch_02 Settlement Edit, GitHub Release Link, Quick Actions Edit & Themes Pro Gate
  String get keepCurrent => t('පවතින අගයන් තබන්න', 'Keep Current');
  String get editSettlement => t('සංස්කරණය කරන්න', 'Edit');
  String get openGitHubReleases => t('GitHub Releases පිටුව', 'Open GitHub Releases');
  String get quickActionsEditTitle => t('ක්ෂණික ක්‍රියා සංස්කරණය (Quick Actions)', 'Customize Dashboard Quick Actions');
  String get quickActionsEditHint => t('මුල් පිටුවේ පෙන්විය යුතු ක්ෂණික බොත්තම් තෝරන්න', 'Choose which Quick Action buttons appear on the Dashboard');
  String get tapTileForHistory => t('ඉතිහාසය බැලීමට කාඩ්පත ක්ලික් කරන්න', 'Tap any tile to view history');
  String get stockPriceLabel => t('ඒකක මිල (Rs.)', 'Stock Price (Rs.)');
  String get commissionPriceLabel => t('කොමිස් මුදල (Rs.)', 'Commission (Rs.)');

  // v1.1.5 Split Settlement, User Agreement, Today Full Bills, Bank Payment, Branding Footer, Non-Stock Bill
  String get splitAll => t('සියල්ල (All)', 'All');
  String get splitByDate => t('දිනය අනුව', 'By Date');
  String get splitCustom => t('තෝරාගත් තොග', 'Custom Stock');
  String get userAgreementTitle => t('පරිශීලක ගිවිසුම (User Agreement)', 'User Agreement & Terms of Use');
  String get acceptAndContinue => t('එකඟ වී ඉදිරියට යන්න', 'Accept & Continue');
  String get todayFullBills => t('අද සියලු බිල්පත්', "Today's Full Bills");
  String get bankDetailsTitle => t('බැංකු ගිණුම් තොරතුරු (Bank Details)', 'Bank Details');
  String get bankNameLabel => t('බැංකුවේ නම', 'Bank Name');
  String get bankAccountNameLabel => t('ගිණුම් හිමියාගේ නම', 'Account Holder Name');
  String get bankAccountNumberLabel => t('ගිණුම් අංකය', 'Account Number');
  String get bankBranchLabel => t('ශාඛාව (Branch)', 'Branch');
  String get showBankOnBill => t('බිල්පතේ බැංකු විස්තර පෙන්වන්න', 'Show Bank Details on Bill');
  String get showBrandingFooterLabel => t('App ප්‍රචාරක පාදක සටහන පෙන්වන්න ("Fruit Wholesale POS by Harshana")', 'Show App Branding Footer ("Fruit Wholesale POS by Harshana")');
  String get nonStockBillTitle => t('තොග-රහිත බිල (Non-Stock Bill)', 'Non-Stock Bill (Quick Print)');
  String get nonStockBillHint => t('මෙය තොග හෝ විකුණුම් පද්ධතියට බලපාන්නේ නැත (බිල් අංකයක් නොමැත)', 'Does not affect stock or sales records • Prints without Invoice No');
  String get bankSalesLabel => t('බැංකු විකුණුම් (Bank)', 'Bank Sales');
  String get bankSales => bankSalesLabel;
  String get bankPayment => t('බැංකු ගෙවීම (Bank)', 'Bank Payment');

  // v1.1.6 Cheque Credit (2 Bills + Shop Copy Signature), Old Credit History & Optional Previous Balance on Bill
  String get chequePayment => t('චෙක්පත් ගෙවීම (Cheque)', 'Cheque Payment');
  String get chequePaymentHint => t(
      'බිල්පත් 2ක් මුද්‍රණය වේ (පාරිභෝගික පිටපත + අත්සන සහිත ආයතන පිටපත)',
      'Prints 2 bills (Customer Copy + Shop Copy with Signature Space)');
  String get chequeNoLabel => t('චෙක්පත් අංකය (විකල්ප)', 'Cheque No / Bank (Optional)');
  String get customerCopy => t('පාරිභෝගික පිටපත (CUSTOMER COPY)', 'CUSTOMER COPY');
  String get shopCopy => t('ආයතන පිටපත (SHOP COPY)', 'SHOP COPY');
  String get customerSignature => t('ගැනුම්කරුගේ අත්සන (Signature)', 'Customer Signature');
  String get oldCreditHistory => t('පැරණි ණය ඉතිහාසය (Old Credit History)', 'Old Credit History');
  String get addOldCredit => t('පැරණි ණය එක් කරන්න', 'Add Old Credit');
  String get includePrevCreditOnBill => t(
      'ගැනුම්කරුගේ පැරණි ණය ශේෂය බිලට එක් කරන්න (විකල්ප)',
      'Include Customer Credit Balance on Bill (Optional)');
  String get previousCreditBalance => t('පැරණි ණය ශේෂය', 'Previous Credit Balance');
  String get totalOutstandingWithBill => t('මුළු ණය ශේෂය', 'Total Outstanding Balance');
}
