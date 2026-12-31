import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:http/http.dart' as http;

Map<String, dynamic> _invoiceMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
String _invoiceText(dynamic value, [String fallback = 'Not Provided']) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? fallback : text;
}
double _invoiceNumber(dynamic value) =>
    value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '') ?? 0;
String _money(double value) => 'INR ${value.toStringAsFixed(2)}';
String _invoicePdfCode(dynamic value) {
  final raw = value?.toString().trim() ?? '';
  final cleaned = raw.replaceAll(RegExp(r'[^A-Za-z0-9./-]'), '');
  return cleaned.isEmpty ? 'N/A' : cleaned;
}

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

  pw.MemoryImage? logo;
  try {
    final logoResponse = await http.get(Uri.parse('https://bwbzcohfordgshszwggg.supabase.co/storage/v1/object/public/Workly%20Mart/file_00000000ec1092118e98f969c668e53f.png')).timeout(const Duration(seconds: 8));
    if (logoResponse.statusCode == 200 && logoResponse.bodyBytes.isNotEmpty) {
      logo = pw.MemoryImage(logoResponse.bodyBytes);
    }
  } catch (_) {
    // Keep invoice generation available offline with the WM monogram fallback.
  }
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
      _invoicePdfCode(product['hsn_code']),
      quantity.toStringAsFixed(quantity.truncateToDouble() == quantity ? 0 : 2),
      _money(unitPrice), _money(taxable),
      rate > 0 ? '${rate.toStringAsFixed(2)}%' : 'N/A',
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
  final invoiceRef = 'WM-${_invoiceText(seller['seller_code'], 'SELLER')}-${cleanId.substring(0, cleanId.length < 12 ? cleanId.length : 12).toUpperCase()}';
  final ink = PdfColor.fromHex('#17382B');
  final green = PdfColor.fromHex('#DFF2E4');
  final muted = PdfColor.fromHex('#5D6B63');

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(20, 18, 20, 22),
    theme: pw.ThemeData.withFont(base: pw.Font.helvetica(), bold: pw.Font.helveticaBold()),
    footer: (context) => pw.Container(
      padding: const pw.EdgeInsets.only(top: 8),
      decoration: pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: PdfColors.grey300))),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('Workly Mart | Marketplace Order Document', style: pw.TextStyle(fontSize: 7.5, color: muted)),
        pw.Text('Page ${context.pageNumber} of ${context.pagesCount}', style: pw.TextStyle(fontSize: 7.5, color: muted)),
      ]),
    ),
    build: (context) => [
      pw.Container(
        padding: const pw.EdgeInsets.all(16),
        decoration: pw.BoxDecoration(color: ink, borderRadius: const pw.BorderRadius.all(pw.Radius.circular(12))),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
          pw.Container(
            width: 42, height: 42, alignment: pw.Alignment.center,
            decoration: const pw.BoxDecoration(color: PdfColors.white, shape: pw.BoxShape.circle),
            child: logo == null
                ? pw.Text('WM', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: ink))
                : pw.Padding(padding: const pw.EdgeInsets.all(4), child: pw.Image(logo, fit: pw.BoxFit.contain)),
          ),
          pw.SizedBox(width: 11),
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('WORKLY MART', style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold, color: PdfColors.white, letterSpacing: 1.1)),
            pw.Text(gstRegistered ? 'SELLER TAX INVOICE' : 'SELLER INVOICE', style: pw.TextStyle(fontSize: 8, color: PdfColors.white, letterSpacing: 1.4)),
          ])),
          pw.Text('INVOICE', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
        ]),
      ),
      pw.SizedBox(height: 14),
      pw.Container(
        padding: const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(color: green, borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8))),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('SOLD BY', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold, color: muted, letterSpacing: 1)),
            pw.SizedBox(height: 4),
            pw.Text(legalName, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: ink)),
            pw.Text(billingAddress, style: const pw.TextStyle(fontSize: 8.5)),
            if (_invoiceText(seller['billing_city'], '').isNotEmpty)
              pw.Text('${_invoiceText(seller['billing_city'], '')}, ${_invoiceText(seller['billing_state'], '')} ${_invoiceText(seller['billing_pincode'], '')}', style: const pw.TextStyle(fontSize: 8.5)),
            if (gstRegistered) pw.Text('GSTIN: $gstin', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
            pw.Text('Store: ${_invoiceText(seller['store_name'], '')}', style: const pw.TextStyle(fontSize: 8.5)),
          ])),
          pw.SizedBox(width: 10),
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Text(invoiceRef, textAlign: pw.TextAlign.right, style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: ink)),
            pw.SizedBox(height: 5),
            pw.Text('Order ID', style: pw.TextStyle(fontSize: 7, color: muted)),
            pw.Text(orderId, textAlign: pw.TextAlign.right, style: const pw.TextStyle(fontSize: 8)),
            pw.SizedBox(height: 4),
            pw.Text('Invoice Date', style: pw.TextStyle(fontSize: 7, color: muted)),
            pw.Text(invoiceDate, style: const pw.TextStyle(fontSize: 8)),
            pw.SizedBox(height: 4),
            pw.Text('Payment: ${_invoiceText(order['payment_method'], 'Unknown')} / ${_invoiceText(order['payment_status'], 'Unknown')}', textAlign: pw.TextAlign.right, style: const pw.TextStyle(fontSize: 7.5)),
          ])),
        ]),
      ),
      pw.SizedBox(height: 13),
      pw.Text('BILL TO / SHIP TO', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: ink, letterSpacing: .6)),
      pw.SizedBox(height: 5),
      pw.Container(
        width: double.infinity, padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300), borderRadius: const pw.BorderRadius.all(pw.Radius.circular(7))),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(_invoiceText(address['name'], _invoiceText(customer['full_name'], 'Customer')), style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
          pw.Text([
            address['address_line1'] ?? address['address'], address['address_line2'],
            address['landmark'], address['city'], address['district'], address['state'],
            address['pincode'], address['country_name'] ?? 'India',
          ].where((v) => v != null && v.toString().trim().isNotEmpty).join(', '), style: const pw.TextStyle(fontSize: 8.5)),
          pw.Text('Mobile: ${_invoiceText(address['phone'], _invoiceText(customer['phone']))}', style: const pw.TextStyle(fontSize: 8)),
          if (_invoiceText(address['email'], _invoiceText(customer['email'], '')).isNotEmpty)
            pw.Text('Email: ${_invoiceText(address['email'], _invoiceText(customer['email'], ''))}', style: const pw.TextStyle(fontSize: 8)),
        ]),
      ),
      pw.SizedBox(height: 14),
      pw.Text('ORDERED PRODUCTS', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: ink, letterSpacing: .6)),
      pw.SizedBox(height: 6),
      pw.TableHelper.fromTextArray(
        headers: const ['#', 'Product', 'HSN', 'Qty', 'Unit Price', 'Taxable', 'GST', 'Tax', 'Total'],
        data: rows,
        headerStyle: pw.TextStyle(fontSize: 6.4, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
        cellStyle: const pw.TextStyle(fontSize: 6.2),
        headerDecoration: pw.BoxDecoration(color: ink),
        oddRowDecoration: pw.BoxDecoration(color: PdfColors.grey100),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 6),
        border: pw.TableBorder.all(color: PdfColors.grey300, width: .35),
        columnWidths: {0: const pw.FixedColumnWidth(15), 1: const pw.FlexColumnWidth(2.3), 2: const pw.FixedColumnWidth(30)},
      ),
      pw.SizedBox(height: 12),
      pw.Align(alignment: pw.Alignment.centerRight, child: pw.Container(
        width: 235, padding: const pw.EdgeInsets.all(11),
        decoration: pw.BoxDecoration(color: PdfColors.grey100, borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8))),
        child: pw.Column(children: [
          _summary(gstRegistered ? 'Taxable Value' : 'Product Subtotal', taxableTotal),
          if (gstRegistered && interstate) _summary('IGST', igst),
          if (gstRegistered && !interstate) _summary('CGST', cgst),
          if (gstRegistered && !interstate) _summary('SGST', sgst),
          _summary('Customer Delivery Charge', delivery),
          pw.Divider(color: PdfColors.grey500),
          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text('GRAND TOTAL', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: ink)),
            pw.Text(_money(orderTotal), style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: ink)),
          ]),
        ]),
      )),
      pw.SizedBox(height: 15),
      pw.Container(
        padding: const pw.EdgeInsets.all(9),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300), borderRadius: const pw.BorderRadius.all(pw.Radius.circular(7))),
        child: pw.Text('Tax classification and GST amounts are calculated from the seller-entered product HSN and GST details. The seller named above is responsible for the accuracy of this invoice.', style: pw.TextStyle(fontSize: 7.5, color: muted)),
      ),
      pw.SizedBox(height: 20),
      pw.Align(alignment: pw.Alignment.centerRight, child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Text('For $legalName', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 28),
        pw.Text('Authorised Signatory', style: const pw.TextStyle(fontSize: 8)),
      ])),
      pw.SizedBox(height: 10),
      pw.Text('Issued by the seller named above. Workly Mart is the marketplace platform and not the seller of these products.', style: pw.TextStyle(fontSize: 7.5, color: muted)),
    ],
  ));
  await Printing.layoutPdf(onLayout: (_) async => doc.save());
}

pw.Widget _summary(String label, double amount) => pw.Padding(
  padding: const pw.EdgeInsets.symmetric(vertical: 3),
  child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
    pw.Text(label, style: const pw.TextStyle(fontSize: 8)), pw.Text(_money(amount), style: const pw.TextStyle(fontSize: 8)),
  ]),
);
