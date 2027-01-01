import 'package:pdf/pdf.dart';
import 'workly_spacing.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

Map<String, dynamic> _invoiceMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
String _invoiceText(dynamic value, [String fallback = 'Not Provided']) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? fallback : text;
}
double _invoiceNumber(dynamic value) =>
    value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '') ?? 0;
String _money(double value) => 'INR ${value.toStringAsFixed(2)}';

Future<void> printSellerInvoice({
  required Map<String, dynamic> seller,
  required Map<String, dynamic> order,
  required List<Map<String, dynamic>> items,
}) async {
  final legalName = _invoiceText(seller['legal_business_name'], '');
  final billingAddress = _invoiceText(seller['billing_address'], '');
  if (legalName.isEmpty || billingAddress.isEmpty) {
    throw Exception('Seller legal name and registered billing address are required. Complete Invoice Details in Store Settings.');
  }
  final gstin = _invoiceText(seller['gstin'], '');
  final gstRegistered = seller['gst_registered'] == true;
  if (gstRegistered && !RegExp(r'^[0-9A-Z]{15}$').hasMatch(gstin)) {
    throw Exception('A valid 15-character GSTIN is required for a GST-registered seller.');
  }
  final address = _invoiceMap(order['delivery_address']);
  final customer = _invoiceMap(order['customer']);
  final orderId = _invoiceText(order['id'], 'Unknown');
  final cleanId = orderId.replaceAll('-', '');
  final createdAt = DateTime.tryParse(_invoiceText(order['created_at'], ''))?.toLocal();
  final invoiceDate = createdAt == null ? 'Date Not Available' :
      '${createdAt.day.toString().padLeft(2, '0')}/${createdAt.month.toString().padLeft(2, '0')}/${createdAt.year}';
  final sellerState = _invoiceText(seller['billing_state'], _invoiceText(seller['state'], ''));
  final buyerState = _invoiceText(address['state'], '');
  if (gstRegistered && (sellerState.isEmpty || buyerState.isEmpty)) {
    throw Exception('Seller billing state and customer delivery state are required to determine the GST type.');
  }
  final interstate = sellerState.isNotEmpty && buyerState.isNotEmpty &&
      sellerState.toLowerCase() != buyerState.toLowerCase();

  final doc = pw.Document();
  final rows = <List<String>>[];
  double taxableTotal = 0, taxTotal = 0, itemGrossTotal = 0;
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    final product = _invoiceMap(item['products']);
    final quantity = _invoiceNumber(item['quantity']);
    final unitPrice = _invoiceNumber(item['unit_price']);
    final lineGross = quantity * unitPrice;
    final rate = gstRegistered ? _invoiceNumber(product['gst_rate']) : 0.0;
    if (gstRegistered && (rate <= 0 || product['gst_price_inclusive'] != true || _invoiceText(product['hsn_code'], '').isEmpty)) {
      throw Exception('GST-registered sellers must enter each product HSN code and GST rate, and confirm that the listed price includes GST, before issuing this invoice.');
    }
    final lineTax = rate > 0 ? lineGross * rate / (100 + rate) : 0.0;
    final taxable = lineGross - lineTax;
    taxableTotal += taxable;
    taxTotal += lineTax;
    itemGrossTotal += lineGross;
    rows.add([
      '${i + 1}', _invoiceText(product['name'], 'Product'),
      _invoiceText(product['hsn_code'], 'Not Provided'),
      quantity.toStringAsFixed(quantity.truncateToDouble() == quantity ? 0 : 2),
      _money(unitPrice), _money(taxable),
      rate > 0 ? '${rate.toStringAsFixed(2)}%' : 'Not Declared',
      _money(lineTax), _money(lineGross),
    ]);
  }
  final quote = _invoiceMap(order['delivery_quote']);
  final rateRows = quote['rates'] is List ? quote['rates'] as List : <dynamic>[];
  final sellerId = seller['id']?.toString() ?? '';
  final delivery = rateRows.where((raw) {
    final rate = _invoiceMap(raw);
    return rate['seller_id']?.toString() == sellerId &&
        rate['delivery_payer']?.toString().toLowerCase() == 'customer';
  }).fold<double>(0, (sum, raw) => sum + _invoiceNumber(_invoiceMap(raw)['estimated_charge']));
  final orderTotal = itemGrossTotal + delivery;
  final cgst = interstate ? 0.0 : taxTotal / 2;
  final sgst = interstate ? 0.0 : taxTotal / 2;
  final igst = interstate ? taxTotal : 0.0;

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(28),
    build: (context) => [
      pw.Text('SELLER INVOICE',
          style: pw.TextStyle(fontSize: 19, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 8),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(legalName, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          pw.Text(billingAddress),
          if (_invoiceText(seller['billing_city'], '').isNotEmpty)
            pw.Text('${_invoiceText(seller['billing_city'], '')}, ${_invoiceText(seller['billing_state'], '')} ${_invoiceText(seller['billing_pincode'], '')}'),
          if (gstRegistered) pw.Text('GSTIN: $gstin'),
          pw.Text('Store: ${_invoiceText(seller['store_name'], '')}'),
        ])),
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text('Invoice Reference: WM-${_invoiceText(seller['seller_code'], 'SELLER')}-${cleanId.substring(0, cleanId.length < 12 ? cleanId.length : 12).toUpperCase()}'),
          pw.Text('Order ID: $orderId'),
          pw.Text('Invoice Date: $invoiceDate'),
          pw.Text('Payment: ${_invoiceText(order['payment_method'], 'Unknown')} / ${_invoiceText(order['payment_status'], 'Unknown')}'),
        ])),
      ]),
      pw.Divider(),
      pw.Text('BILL TO / SHIP TO', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
      pw.Text(_invoiceText(address['name'], _invoiceText(customer['full_name'], 'Customer'))),
      pw.Text([
        address['address_line1'] ?? address['address'], address['address_line2'],
        address['landmark'], address['city'], address['district'], address['state'],
        address['pincode'], address['country_name'] ?? 'India',
      ].where((v) => v != null && v.toString().trim().isNotEmpty).join(', ')),
      pw.Text('Mobile: ${_invoiceText(address['phone'], _invoiceText(customer['phone']))}'),
      if (_invoiceText(address['email'], _invoiceText(customer['email'], '')).isNotEmpty)
        pw.Text('Email: ${_invoiceText(address['email'], _invoiceText(customer['email'], ''))}'),
      pw.SizedBox(height: 14),
      pw.TableHelper.fromTextArray(
        headers: const ['#', 'Product', 'HSN', 'Qty', 'Unit Price', 'Taxable', 'GST', 'Tax', 'Total'],
        data: rows,
        headerStyle: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold),
        cellStyle: const pw.TextStyle(fontSize: 6.5),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
        border: pw.TableBorder.all(color: PdfColors.grey500, width: .4),
        columnWidths: {0: const pw.FixedColumnWidth(16), 1: const pw.FlexColumnWidth(2.4), 2: const pw.FixedColumnWidth(38)},
      ),
      pw.SizedBox(height: 12),
      pw.Align(alignment: pw.Alignment.centerRight, child: pw.SizedBox(width: 245, child: pw.Column(children: [
        _summary('Taxable Value', taxableTotal),
        if (interstate) _summary('IGST', igst),
        if (!interstate) _summary('CGST', cgst),
        if (!interstate) _summary('SGST', sgst),
        _summary('Delivery Charge', delivery),
        pw.Divider(),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text('Grand Total', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.Text(_money(orderTotal),
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        ]),
      ]))),
      pw.SizedBox(height: 18),
      pw.Text('HSN and GST rates are shown only from seller-entered product data. Verify tax classification and invoice particulars before issuing.'),
      pw.SizedBox(height: 20),
      pw.Align(alignment: pw.Alignment.centerRight, child: pw.Text('For $legalName\nAuthorised Signatory')),
      pw.Divider(),
      pw.Text('Issued by the seller named above. Workly Mart is the marketplace platform.',
          style: const pw.TextStyle(fontSize: 8)),
    ],
  ));
  await Printing.layoutPdf(onLayout: (_) async => doc.save());
}

pw.Widget _summary(String label, double amount) => pw.Padding(
  padding: const pw.EdgeInsets.symmetric(vertical: 2),
  child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
    pw.Text(label), pw.Text(_money(amount)),
  ]),
);
