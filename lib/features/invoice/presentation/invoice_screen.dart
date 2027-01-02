import '../../../core/shop_language.dart';
import '../../../core/paper_pdf.dart';
import '../../billing/domain/bill_detail_view.dart';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:intl/intl.dart';
import '../../../core/constants.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/common.dart';
import '../../billing/domain/billing_calculator.dart';

const invoiceNavy = Color(0xFF242220);
const invoiceGold = Color(0xFF914516);
const invoicePale = Color(0xFFFFFFFF);
const invoiceWarm = Color(0xFFF3EFE9);
const invoiceMuted = Color(0xFF514B47);
const defaultInvoiceTerms = '1) Rent is cycle-based (15/20/30 days as per bill).\n2) Transport/Loading/Unloading applies only in first cycle.\n3) Advance is a refundable security deposit.\n4) Damaged or missing materials are charged separately.\n5) Payment is due within the agreed period.';

class InvoiceData {
  InvoiceData(this.bill, {this.terms = defaultInvoiceTerms, int? cycleIndex}) {
    allCycles = (bill['cycles'] as List? ?? const []).cast<Map>();
    final selected = cycleIndex ?? (allCycles.isEmpty ? 1 : allCycles.length);
    if (selected < 1 || selected > allCycles.length + 1) {
      throw RangeError.range(selected, 1, allCycles.length + 1, 'cycleIndex');
    }
    statement = RentalStatement(bill, selected);
    isUpcoming = selected > allCycles.length;
    if (isUpcoming && bill['status'] == 'closed') {
      throw StateError('Closed bills have no upcoming rental cycle.');
    }
    final start = parseBillingDate(bill['start_date']);
    final days = ((bill['cycle_days'] as num?)?.toInt() ?? 30).clamp(1, 3650);
    final from = start?.add(Duration(days: (selected - 1) * days));
    final snap = snapshotForCycle(bill, selected);
    final quantities = (snap['qty'] as Map).map<String, int>(
      (key, value) => MapEntry('$key', (value as num).toInt()));
    final wood = (snap['wood'] as Map).map<String, Map<String, int>>(
      (key, value) => MapEntry('$key', (value as Map).map<String, int>(
        (size, count) => MapEntry('$size', (count as num).toInt()))));
    rent = calculateRent(quantities, wood, bill);
    final selectedCycle = isUpcoming ? <String, dynamic>{
      'index': selected,
      'start_date': from == null ? '—' : dateKey(from),
      'end_date': from == null ? '—' : dateKey(from.add(Duration(days: days - 1))),
      'rent': rent.rentTotal,
      'transport': selected == 1 ? transportTotal(bill) : 0.0,
      'total': moneyRound(rent.rentTotal + (selected == 1 ? transportTotal(bill) : 0.0)),
    } : allCycles[selected - 1];
    cycle = selectedCycle;
    cycles = [selectedCycle];
    final recorded = (bill['payments'] as List? ?? const []).cast<Map>();
    payments = isUpcoming ? [] : recorded.where((p) => p['cycle_index'] == selected &&
      (p['cycle_start_date'] == null || p['cycle_start_date'] == selectedCycle['start_date']) &&
      (p['cycle_end_date'] == null || p['cycle_end_date'] == selectedCycle['end_date']))
      .toList();
    // Old bills have payments without a cycle index. Assign those credits to
    // the oldest outstanding cycles for display only; never modify the ledger.
    if (!isUpcoming) {
      final remaining = {for (final c in allCycles)
        (c['index'] as num).toInt(): ((c['total'] as num).toDouble() - recorded
          .where((p) => p['cycle_index'] == c['index'])
          .fold<double>(0, (sum, p) => sum + ((p['amount'] as num?)?.toDouble() ?? 0)))
          .clamp(0, double.infinity).toDouble()};
      for (final payment in recorded.where((p) => p['cycle_index'] == null)) {
        var credit = (payment['amount'] as num?)?.toDouble() ?? 0;
        for (final c in allCycles) {
          final index = (c['index'] as num).toInt();
          final applied = credit.clamp(0, remaining[index]!).toDouble();
          remaining[index] = remaining[index]! - applied;
          credit -= applied;
          if (index == selected && applied > 0) {
            payments.add({...payment, 'amount': applied,
              'note': '${payment['note'] ?? ''} · Allocated from older payment'.trim()});
          }
          if (credit <= 0) break;
        }
      }
    }
    lines = [
      ...rent.materialLines.where((line) => (line['qty'] as int) > 0)
        .map((line) => [line['label'].toString(), line['qty'].toString(),moneyLabel(line['rate']),
          moneyLabel(line['amount'] as num)]),
      ...rent.woodLines.where((line) => (line['total_feet'] as num) > 0)
        .map((line) => [line['label'].toString(),
          line['total_feet'].toString() + ' ft', moneyLabel(line['rate']), moneyLabel(line['amount'] as num)]),
    ];
  }
  final Map<String, dynamic> bill;
  final String terms;
  late final List<Map> allCycles, cycles, payments;
  late final Map cycle;
  late final RentalStatement statement;
  List<(String,num)> get summary => [
    for(final e in statement.earlier.entries) ('Cycle #${e.key} balance',e.value),
    if(statement.previous>0) ('Previous outstanding',statement.previous),
    if(statement.adjustment!=0) ('Bill adjustment',statement.adjustment),
    if(isUpcoming) ('Estimated after renewal',moneyRound(statement.payable+total)),
    (isUpcoming?'CURRENTLY PAYABLE':cycle['index']==allCycles.length?'TOTAL AMOUNT PAYABLE':"PAYABLE THROUGH CYCLE #${cycle['index']}",statement.payable),
  ];
  late final bool isUpcoming;
  late final RentBreakdown rent;
  late final List<List<String>> lines;
  String get number => (bill['bill_no'] ?? '—').toString();
  num get total => (cycle['total'] as num?) ?? 0;
  num get paid => payments.fold<num>(0,
    (sum, p) => sum + ((p['amount'] as num?) ?? 0));
  num get pending => (total - paid).clamp(0, double.infinity);
  num get advance => (bill['advance_locked'] as num?) ?? (bill['advance_amount'] as num?) ?? 0;
  List<List<String>> get cycleRows => cycles.map((c) => [
    c['index'].toString(), displayDate(c['start_date']) + ' – ' + displayDate(c['end_date']),
    moneyLabel((c['rent'] as num?) ?? 0), moneyLabel((c['transport'] as num?) ?? 0),
    moneyLabel((c['total'] as num?) ?? 0),
  ]).toList();
  List<List<String>> get paymentRows => payments.map((p) => [
    displayDate(p['payment_date'] ?? p['date']),
    (p['method'] ?? 'Payment').toString() + (p['note'] == null ? '' : ' · ' + p['note'].toString()),
    moneyLabel((p['amount'] as num?) ?? 0),
  ]).toList();
}

class InvoiceScreen extends ConsumerStatefulWidget {
  const InvoiceScreen({super.key, required this.bill, this.initialCycle});
  final Map<String, dynamic> bill;
  final int? initialCycle;
  @override ConsumerState<InvoiceScreen> createState() => _InvoiceScreenState();
}
class _InvoiceScreenState extends ConsumerState<InvoiceScreen> {
  final capture = GlobalKey();
  bool working = false;
  late int selectedCycle;
  @override void initState() {
    super.initState();
    final count = (widget.bill['cycles'] as List? ?? const []).length;
    selectedCycle = widget.initialCycle ?? (count == 0 ? 1 : count);
  }
  InvoiceData invoiceData() {
    final settings = ref.read(settingsProvider).asData?.value ?? const <Map<String,dynamic>>[];
    final savedTerms = settings.where((row) => row['key'] == 'terms_invoice').firstOrNull?['value'];
    return InvoiceData(widget.bill, cycleIndex: selectedCycle,
      terms: savedTerms is String && savedTerms.trim().isNotEmpty
        ? savedTerms.trim() : defaultInvoiceTerms);
  }
  @override Widget build(BuildContext context) {
    ref.watch(settingsProvider);
    final data = invoiceData();
    final cycles = (widget.bill['cycles'] as List? ?? const []).cast<Map>();
    final first = parseBillingDate(widget.bill['start_date']);
    final days = (widget.bill['cycle_days'] as num?)?.toInt() ?? 30;
    final nextStart = first?.add(Duration(days: cycles.length * days));
    return Scaffold(appBar: AppBar(title: const ShopText('Rental invoice'), actions: [editNames(context,widget.bill),
      IconButton(onPressed: working ? null : shareImage, tooltip: 'Share as image',
        icon: const Icon(Icons.image_outlined)),
      IconButton(onPressed: working ? null : sharePdf, tooltip: 'Share as PDF',
        icon: const Icon(Icons.picture_as_pdf_outlined)),
    ]), body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 650),
      child: ListView(padding: const EdgeInsets.all(12), children: [
        DropdownButtonFormField<int>(value: selectedCycle, isExpanded: true,
          decoration: const InputDecoration(label:ShopText('Invoice cycle'),
            prefixIcon: Icon(Icons.calendar_month_outlined)),
          items: [
            for (final c in cycles) DropdownMenuItem(value: (c['index'] as num).toInt(),
              child: ShopText('Cycle #${c['index']} · ${displayDate(c['start_date'])} – ${displayDate(c['end_date'])}')),
            if (widget.bill['status'] != 'closed') DropdownMenuItem(value: cycles.length + 1,
              child: ShopText('Upcoming cycle #${cycles.length + 1} · ${nextStart == null ? 'Preview' : displayDate(nextStart)}')),
          ],
          onChanged: working ? null : (value) => setState(() => selectedCycle = value!)),
        if (data.isUpcoming) const Padding(padding: EdgeInsets.symmetric(vertical: 10),
          child: ShopText('Advance preview only · The upcoming charge is not added to the bill until its cycle starts.',
            style: TextStyle(color: invoiceGold, fontWeight: FontWeight.w700))),
        const SizedBox(height: 12),
        RepaintBoundary(key: capture, child: LanguageScope(Output.invoice,child: InvoicePaper(data: data))),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: OutlinedButton.icon(onPressed: working ? null : sharePdf,
            icon: const Icon(Icons.picture_as_pdf_outlined), label: const ShopText('Share PDF'))),
          const SizedBox(width: 8),
          Expanded(child: FilledButton.icon(onPressed: working ? null : shareImage,
            icon: const Icon(Icons.share_outlined), label: const ShopText('Share image'))),
        ]),
      ]))));
  }
  Future<void> shareImage() async {
    setState(() => working = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary = capture.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 4);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await SharePlus.instance.share(ShareParams(files: [
        XFile.fromData(bytes!.buffer.asUint8List(), mimeType: 'image/png',
          name: 'SA-Traders-${widget.bill['bill_no']}-Cycle-$selectedCycle.png'),
      ]));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: ShopText('Could not share image: $error')));
    } finally { if (mounted) setState(() => working = false); }
  }
  Future<void> sharePdf() async {
    setState(() => working = true);
    try {
      final logo = await rootBundle.load('assets/sa-traders-logo.jpg');
      final bytes = languages.mode(Output.invoice)!=Lang.english ? await paperPdf(capture) : await buildInvoicePdf(invoiceData(), logo.buffer.asUint8List());
      await Printing.sharePdf(bytes: bytes, filename:
        'SA-Traders-${widget.bill['bill_no']}-Cycle-$selectedCycle.pdf');
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: ShopText('Could not create PDF: $error')));
    } finally { if (mounted) setState(() => working = false); }
  }
}

class InvoicePaper extends StatelessWidget {
  const InvoicePaper({super.key, required this.data});
  final InvoiceData data;
  @override Widget build(BuildContext context) {
    LanguageUpdates.watch(context);
    final b = {...data.bill,"name":billPerson(data.bill,Output.invoice),"place":billPerson(data.bill,Output.invoice,site:true)};
    return FittedBox(fit:BoxFit.fitWidth,alignment:Alignment.topCenter,
      child:MediaQuery.withNoTextScaling(child:Container(width:485,color: Colors.white, padding: const EdgeInsets.all(20),
      child: DefaultTextStyle(style: const TextStyle(fontFamily: 'serif',
        fontSize: 10, color: invoiceNavy),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [InvoiceMark(), SizedBox(width: 7),
                Flexible(child: ShopText(businessName, maxLines: 1,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)))]),
              const ShopText('SCAFFOLDING & CONSTRUCTION MATERIALS', style:
                TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: invoiceGold)),
              const SizedBox(height: 4),
              const ShopText(businessAddress + ' · Ph: ' + businessPhones,
                style: TextStyle(fontSize: 8, color: invoiceMuted)),
            ])),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              ShopText(data.isUpcoming ? 'UPCOMING · ADVANCE PREVIEW' : 'RENTAL INVOICE',
                style: const TextStyle(fontSize: 8, color: invoiceMuted)),
              const SizedBox(height: 4),
              ShopText('#${data.number}',style:const TextStyle(fontSize:24,fontWeight:FontWeight.w900)),
              ShopText('Date: ' + displayDate(shopDay()), style: const TextStyle(fontSize: 8)),
              ShopText('Cycle #${data.cycle['index']}',
                style: const TextStyle(fontSize: 8)),
            ]),
          ]),
          const SizedBox(height: 10), Container(height: 2, color: invoiceGold),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _info('BILL TO', [
              (b['name'] ?? 'Customer').toString(), 'Mobile: ' + (b['mobile'] ?? '—').toString(),
              'Site: ' + (b['place'] ?? '—').toString()])),
            const SizedBox(width: 8),
            Expanded(child: _info('BILLING DETAILS', [
              'Period: ${displayDate(data.cycle['start_date'])} – ${displayDate(data.cycle['end_date'])}',
              'Cycle: ' + (b['cycle_days'] ?? 30).toString() + ' days',
              'Status: ' + (data.isUpcoming ? 'ADVANCE PREVIEW' :
                (b['status'] ?? 'OPEN').toString().toUpperCase())])),
          ]),
          _caption('MATERIALS'), _heading(const ['ITEM', 'QTY', 'RATE', 'AMOUNT (₹)'], const [8, 4, 5, 7]),
          if (data.lines.isEmpty) _row(const ['No chargeable material', '', '', ''], const [8, 4, 5, 7]),
          ...data.lines.map((line) => _row(line, const [8, 4, 5, 7])),
          _row(['Materials total', '', '', moneyLabel(data.rent.rentTotal)], const [8, 4, 5, 7], highlight: true),
          _caption('RENTAL CYCLE #${data.cycle['index']}'),
          _heading(const ['#', 'PERIOD', 'RENT', 'TRANSPORT', 'TOTAL'], const [1, 6, 3, 3, 3]),
          if (data.cycles.isEmpty) _row(const ['—', 'No cycles yet', '', '', ''], const [1, 6, 3, 3, 3]),
          ...data.cycleRows.asMap().entries.map((entry) =>
            _row(entry.value, const [1, 6, 3, 3, 3],
              highlight: entry.key == data.cycleRows.length - 1)),
          _caption('PAYMENTS RECEIVED'),
          _heading(const ['DATE', 'METHOD / NOTE', 'AMOUNT'], const [2, 4, 2]),
          if (data.payments.isEmpty) _row(const ['—', 'No payment recorded', '—'], const [2, 4, 2]),
          ...data.paymentRows.map((line) => _row(line, const [2, 4, 2])),
          const SizedBox(height: 12),
          Container(decoration: BoxDecoration(color: invoiceWarm,
            border: Border.all(color: invoicePale), borderRadius: BorderRadius.circular(8)),
            child: Column(children: [
              Padding(padding: const EdgeInsets.all(10), child: Row(children: [
                _total(data.isUpcoming ? 'UPCOMING CYCLE RENT' : 'CYCLE DUE', data.total),
                _total('CYCLE PAID', data.paid),
                _total(data.isUpcoming ? 'UPCOMING RENT' : 'PENDING', data.pending, gold: true),
              ])),
              for(final line in data.summary)
                Container(color:line==data.summary.last?const Color(0xff162b49):Colors.white,
                  padding:const EdgeInsets.symmetric(horizontal:10,vertical:6),
                  child:DefaultTextStyle(style:TextStyle(fontSize:13,fontWeight:FontWeight.w600,
                    color:line==data.summary.last?Colors.white:const Color(0xff162b49)),
                    child:Row(children:[Expanded(child:ShopText(line.$1)),ShopText(moneyLabel(line.$2))]))),
              Container(width: double.infinity, color: Colors.white, padding: const EdgeInsets.all(7),
                child: ShopText('Advance: ' + moneyLabel(data.advance) + ' (Refundable)  ·  '
                  + (b['cycle_days'] ?? 30).toString() + '-day cycle  ·  Transport Cycle #1 only',
                  style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w700))),
            ])),
          const SizedBox(height: 12),
          Container(width: double.infinity, color: invoicePale,
            padding: const EdgeInsets.all(8), child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                const ShopText('TERMS & CONDITIONS', style: TextStyle(fontSize: 8,
                  fontWeight: FontWeight.w900, color: invoiceNavy)),
                const SizedBox(height: 4),
                ShopText(data.terms==defaultInvoiceTerms?bilingual(data.terms,"1) பில்லின்படி 15/20/30 நாட்களுக்கு வாடகை.\n2) போக்குவரத்து மற்றும் ஏற்று இறக்குக் கூலி முதல் சுற்றில் மட்டும்.\n3) முன்பணம் திருப்பித் தரப்படும் வைப்பு.\n4) சேதமான அல்லது காணாமல் போன பொருட்களுக்குத் தனிக் கட்டணம்.\n5) ஒப்புக்கொண்ட காலத்தில் பணம் செலுத்தவும்.",languages.mode(Output.invoice),separator:"\n"):data.terms, style: const TextStyle(fontSize: 8.5, height: 1.3)),
              ])),
          const SizedBox(height: 28),
          const Row(children:[Expanded(child:Divider(color:invoiceMuted)),SizedBox(width:155),Expanded(child:Divider(color:invoiceMuted))]),
          const Row(children: [
            Expanded(child: ShopText('CUSTOMER SIGNATURE', style: TextStyle(color: invoiceMuted, fontSize: 8))),
            Expanded(child: ShopText('FOR S.A TRADERS', textAlign: TextAlign.right,
              style: TextStyle(color: invoiceMuted, fontSize: 8))),
          ]),
        ])))));
  }
  Widget _info(String label, List<String> values) => Container(
    color: invoicePale, padding: const EdgeInsets.all(8),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ShopText(label, style: const TextStyle(color: invoiceGold, fontSize: 10, fontWeight: FontWeight.w800)),
      const SizedBox(height: 3), ...values.map((v) => ShopText(v, style: const TextStyle(fontSize: 8))),
    ]));
  Widget _caption(String label) => Padding(padding: const EdgeInsets.only(top: 12, bottom: 5),
    child: ShopText(label, style: const TextStyle(color: invoiceGold, fontSize: 10,
      fontWeight: FontWeight.w900, letterSpacing: 1)));
  Widget _heading(List<String> values, List<int> widths) => Container(decoration:const BoxDecoration(border:Border(bottom:BorderSide(color:invoiceNavy))),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
    child: Row(children: List.generate(values.length, (i) => Expanded(flex: widths[i],
      child: ShopText(values[i], textAlign: i == 0 ? TextAlign.left : TextAlign.right,
        style: const TextStyle(color: invoiceNavy, fontSize: 9, fontWeight: FontWeight.w800))))));
  Widget _row(List<String> values, List<int> widths, {bool highlight = false}) =>
    Container(decoration:BoxDecoration(color: highlight ? invoiceWarm : Colors.white,border:const Border(bottom:BorderSide(color:Color(0xffd5cec5),width:.6))),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Row(children: List.generate(values.length, (i) => Expanded(flex: widths[i],
        child: ShopText(values[i],
          textAlign: i == 0 ? TextAlign.left : TextAlign.right,
          style: TextStyle(fontSize: 9, fontWeight: highlight ? FontWeight.w800 : FontWeight.w500))))));
  Widget _total(String label, num value, {bool gold = false}) => Expanded(
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ShopText(label, style: const TextStyle(color: invoiceMuted, fontSize: 8)),
      FittedBox(child: ShopText(moneyLabel(value), style: TextStyle(
        color: gold ? invoiceGold : invoiceNavy, fontSize: 15, fontWeight: FontWeight.w900))),
    ]));
}

class InvoiceMark extends StatelessWidget {
  const InvoiceMark({super.key});
  @override Widget build(BuildContext context) => Container(width: 32, height: 32,
    decoration: BoxDecoration(color: invoicePale, borderRadius: BorderRadius.circular(6),
      border: Border.all(color: invoiceGold, width: 1.3)),
    alignment: Alignment.center,
    child: const ShopText('SA', style: TextStyle(color: invoiceNavy,
      fontWeight: FontWeight.w900, fontSize: 18, letterSpacing: -2)));
}

Future<Uint8List> buildInvoicePdf(InvoiceData data, Uint8List logo) async {
  final navy = PdfColor.fromHex('#242220'), gold = PdfColor.fromHex('#914516');
  final pale = PdfColor.fromHex('#FFFFFF'), warm = PdfColor.fromHex('#F3EFE9');
  final doc = pw.Document(theme:pw.ThemeData.withFont(base:pw.Font.times(),bold:pw.Font.timesBold()));
  String pdfMoney(num value) => 'Rs ' + NumberFormat('#,##,##0.00', 'en_IN').format(value);
  List<String> clean(List<String> row) => row.map((v) => v
    .replaceAll('₹', 'Rs ').replaceAll('—', '-').replaceAll('–', '-')
    .replaceAll('·', '-')).toList();
  pw.Widget heading(List<String> values, List<int> widths) => pw.Container(decoration:pw.BoxDecoration(border:pw.Border(bottom:pw.BorderSide(color:navy))),
    padding: const pw.EdgeInsets.all(6), child: pw.Row(children: List.generate(values.length,
      (i) => pw.Expanded(flex: widths[i], child: pw.Text(values[i],
        textAlign: i == 0 ? pw.TextAlign.left : pw.TextAlign.right,
        style: pw.TextStyle(color: navy, fontSize: 9, fontWeight: pw.FontWeight.bold))))));
  pw.Widget row(List<String> values, List<int> widths, {bool highlight = false}) =>
    pw.Container(decoration:pw.BoxDecoration(color:highlight?warm:PdfColors.white,border:pw.Border(bottom:pw.BorderSide(color:PdfColors.grey400,width:.5))),
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Row(children: List.generate(values.length, (i) => pw.Expanded(
        flex: widths[i], child: pw.Text(clean(values)[i], textAlign: i == 0 ?
          pw.TextAlign.left : pw.TextAlign.right,
          style: pw.TextStyle(fontSize: 10, fontWeight: highlight ? pw.FontWeight.bold : null))))));
  pw.Widget title(String value) => pw.Padding(padding: const pw.EdgeInsets.only(top: 12, bottom: 5),
    child: pw.Text(value, style: pw.TextStyle(color: gold, fontWeight: pw.FontWeight.bold, fontSize: 12)));
  pw.Widget info(String label, List<String> lines) => pw.Expanded(child: pw.Container(
    color: pale, padding: const pw.EdgeInsets.all(9),
    child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text(label, style: pw.TextStyle(color:gold,fontSize: 11, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 4), ...lines.map((v) => pw.Text(clean([v]).first, style: const pw.TextStyle(fontSize: 10))),
    ])));
  doc.addPage(pw.MultiPage(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(30),
    footer:(ctx)=>pw.Container(margin:const pw.EdgeInsets.only(top:10),padding:const pw.EdgeInsets.only(top:6),
      decoration:pw.BoxDecoration(border:pw.Border(top:pw.BorderSide(color:gold,width:.6))),
      child:pw.Row(mainAxisAlignment:pw.MainAxisAlignment.spaceBetween,children:[
        pw.Text("S.A Traders   /   #${data.number}   /   Cycle ${data.cycle['index']}",style:pw.TextStyle(fontSize:8,color:navy)),
        pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}',style:const pw.TextStyle(fontSize:8))])),

    build: (context) => [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Container(width: 36, height: 36, alignment: pw.Alignment.center,
          decoration: pw.BoxDecoration(color: pale, border: pw.Border.all(color: gold)),
          child: pw.Text('SA', style: pw.TextStyle(color: navy, fontSize: 16,
            fontWeight: pw.FontWeight.bold))), pw.SizedBox(width: 9),
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(businessName, style: pw.TextStyle(color: navy, fontSize: 23,
            fontWeight: pw.FontWeight.bold)),
          pw.Text('SCAFFOLDING & CONSTRUCTION MATERIALS',
            style: pw.TextStyle(color: gold, fontSize: 7)),
          pw.Text(businessAddress + ' - Ph: ' + businessPhones,
            style: const pw.TextStyle(fontSize: 9)),
        ])),
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text(data.isUpcoming ? 'UPCOMING - ADVANCE PREVIEW' : 'RENTAL INVOICE',
            style: const pw.TextStyle(fontSize: 8)),
          pw.Text('#${data.number}', style:pw.TextStyle(color:navy,fontSize:26,fontWeight:pw.FontWeight.bold)),
          pw.Text('Date: ' + displayDate(shopDay()),style:const pw.TextStyle(fontSize:10)),
          pw.Text("Cycle #${data.cycle['index']}",style:const pw.TextStyle(fontSize:10)),
        ]),
      ]),
      pw.SizedBox(height: 8), pw.Container(height: 2, color: gold),
      pw.SizedBox(height: 8),
      pw.Row(children: [
        info('BILL TO', [(data.bill['name'] ?? 'Customer').toString(),
          'Mobile: ' + (data.bill['mobile'] ?? '—').toString(),
          'Site: ' + (data.bill['place'] ?? '—').toString()]),
        pw.SizedBox(width: 9),
        info('BILLING DETAILS', ['Period: ${displayDate(data.cycle['start_date'])} - ${displayDate(data.cycle['end_date'])}',
          'Cycle: ' + (data.bill['cycle_days'] ?? 30).toString() + ' days',
          'Status: ' + (data.isUpcoming ? 'ADVANCE PREVIEW' :
            (data.bill['status'] ?? 'OPEN').toString())]),
      ]),
      title('MATERIALS'), heading(const ['ITEM', 'QTY', 'RATE', 'AMOUNT (Rs)'], const [8, 4, 5, 7]),
      if (data.lines.isEmpty) row(const ['No chargeable material', '', '', ''], const [8, 4, 5, 7]),
      ...data.lines.map((v) => row(v, const [8, 4, 5, 7])),
      row(['Materials total', '', '', pdfMoney(data.rent.rentTotal)], const [8, 4, 5, 7], highlight: true),
      title('RENTAL CYCLE #${data.cycle['index']}'),
      heading(const ['#', 'PERIOD', 'RENT', 'TRANSPORT', 'TOTAL'], const [1, 6, 3, 3, 3]),
      if (data.cycles.isEmpty) row(const ['—', 'No cycles yet', '', '', ''], const [1, 6, 3, 3, 3]),
      ...data.cycleRows.asMap().entries.map((entry) =>
        row(entry.value, const [1, 6, 3, 3, 3],
          highlight: entry.key == data.cycleRows.length - 1)),
      title('PAYMENTS RECEIVED'),
      heading(const ['DATE', 'METHOD / NOTE', 'AMOUNT (Rs)'], const [2, 4, 2]),
      if (data.payments.isEmpty) row(const ['—', 'No payment recorded', '—'], const [2, 4, 2]),
      ...data.paymentRows.map((v) => row(v, const [2, 4, 2])),
      pw.SizedBox(height: 12),
      pw.Container(color: warm, padding: const pw.EdgeInsets.all(12),
        child: pw.Row(children: [
          for (final item in [(data.isUpcoming ? 'UPCOMING CYCLE RENT' : 'CYCLE DUE', data.total, navy),
            ('CYCLE PAID', data.paid, navy),
            (data.isUpcoming ? 'UPCOMING RENT' : 'PENDING', data.pending, gold)])
            pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(item.$1, style: pw.TextStyle(color: navy, fontSize: 9)),
                pw.Text(pdfMoney(item.$2), style: pw.TextStyle(color: item.$3, fontSize: 14,
                  fontWeight: pw.FontWeight.bold)),
              ])),
        ])),
      for(final line in data.summary)
        pw.Container(color:line==data.summary.last?navy:warm,padding:const pw.EdgeInsets.all(6),
          child:pw.Row(mainAxisAlignment:pw.MainAxisAlignment.spaceBetween,children:[
            for(final value in [line.$1,pdfMoney(line.$2)])
              pw.Text(value,style:pw.TextStyle(fontSize:11,fontWeight:pw.FontWeight.bold,
                color:line==data.summary.last?PdfColors.white:navy)),
          ])),
      pw.Container(width: double.infinity, color: warm, padding: const pw.EdgeInsets.all(8),
        child: pw.Text('Advance: ' + pdfMoney(data.advance) +
          ' (Refundable)     Transport Cycle #1 only', style: const pw.TextStyle(fontSize: 8))),
      pw.SizedBox(height: 10),
      pw.Container(width: double.infinity, color: pale, padding: const pw.EdgeInsets.all(8),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('TERMS & CONDITIONS', style: pw.TextStyle(color: navy,
            fontWeight: pw.FontWeight.bold, fontSize: 8)),
          pw.SizedBox(height: 4),
          pw.Text(data.terms.replaceAll('₹', 'Rs ').replaceAll('–', '-'),
            style: const pw.TextStyle(fontSize: 9)),
        ])),
      pw.SizedBox(height: 32),
      pw.Row(children:[pw.Container(width:145,height:.6,color:navy),pw.Spacer(),pw.Container(width:145,height:.6,color:navy)]),pw.SizedBox(height:5),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('CUSTOMER SIGNATURE', style: const pw.TextStyle(fontSize: 8)),
        pw.Text('FOR S.A TRADERS', style: const pw.TextStyle(fontSize: 8)),
      ]),
    ]));
  return doc.save();
}
