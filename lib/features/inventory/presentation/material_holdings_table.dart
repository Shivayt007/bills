import '../../../core/shop_language.dart';
import 'package:flutter/material.dart';
import '../../../core/constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/common.dart';
import '../domain/material_holdings.dart';

/// Spreadsheet-like read-only view. Each open rental bill remains its own row.
class MaterialHoldingsTable extends StatelessWidget {
  const MaterialHoldingsTable({super.key, required this.rows,
    required this.showCustomer, required this.onOpenBill});

  final List<MaterialHolding> rows;
  final bool showCustomer;
  final ValueChanged<String> onOpenBill;

  @override Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final total = materialHoldingTotals(rows);
    if(MediaQuery.sizeOf(context).width<840){
      Widget quantities(Map<String,int> items,{bool all=false}){
        final used=materialCatalog.where((s)=>all||(items[s.key]??0)>0);
        if(used.isEmpty)return ShopText('No equipment on rent',style:Theme.of(context).textTheme.bodySmall);
        return Wrap(spacing:6,runSpacing:5,children:[for(final s in used)
          Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:4),
            decoration:BoxDecoration(color:palette.subtle,borderRadius:BorderRadius.circular(7)),
            child:ShopText("${s.label}  ${items[s.key]??0}",style:TextStyle(fontSize:12,color:palette.ink,fontWeight:FontWeight.w600)))]);
      }
      return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        ShopText(showCustomer?'TOTAL ON RENT':'TOTAL MATERIAL PRESENT',style:Theme.of(context).textTheme.labelSmall),
        const SizedBox(height:6),quantities(total,all:true),const SizedBox(height:12),
        for(final row in rows)Material(color:palette.surface,child:InkWell(onTap:()=>onOpenBill(row.billNo),
          child:Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(border:Border(bottom:BorderSide(color:palette.border))),
          child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Row(children:[
              if(showCustomer)Expanded(child:ShopText(row.customerName,style:const TextStyle(fontWeight:FontWeight.bold))),
              Flexible(child:ShopText('#${row.billNo}',style:TextStyle(color:palette.accent,fontWeight:FontWeight.bold))),
              const Icon(Icons.chevron_right,size:18)]),
            ShopText("${displayDate(row.bill['start_date'])} · ${row.bill['place']??'—'}",style:Theme.of(context).textTheme.bodySmall),
            const SizedBox(height:7),quantities(row.quantities)
          ]))))
      ]);
    }
    final totalColor = Theme.of(context).brightness == Brightness.dark
      ? palette.subtle : const Color(0xFFFFF8E3);
    DataCell textCell(String text, {bool strong = false}) => DataCell(ShopText(text,
      maxLines: 1, style: TextStyle(fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
        color: palette.ink)));
    final headers = <DataColumn>[
      if (showCustomer) const DataColumn(label: ShopText('CUSTOMER')),
      const DataColumn(label: ShopText('BILL NO')),
      const DataColumn(label: ShopText('START DATE')),
      const DataColumn(label: ShopText('LOCATION')),
      ...materialCatalog.map((spec) => DataColumn(label: ShopText(spec.label.toUpperCase()))),
    ];
    final body = <DataRow>[
      ...rows.map((row) => DataRow(
        onSelectChanged: (_) => onOpenBill(row.billNo),
        cells: [
          if (showCustomer) textCell(row.customerName),
          textCell('#${row.billNo}', strong: true),
          textCell(displayDate(row.bill['start_date'])),
          textCell('${row.bill['place'] ?? '—'}'),
          ...materialCatalog.map((spec) => textCell('${row.quantities[spec.key] ?? 0}')),
        ],
      )),
      DataRow(color: WidgetStatePropertyAll(totalColor), cells: [
        if (showCustomer) textCell('TOTAL ON RENT', strong: true),
        textCell(showCustomer ? '' : 'TOTAL MATERIAL PRESENT', strong: true),
        textCell(''), textCell(''),
        ...materialCatalog.map((spec) => textCell('${total[spec.key]}', strong: true)),
      ]),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ShopText('Swipe sideways to see all material columns · Tap a bill to open it',
        style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      ClipRRect(borderRadius: BorderRadius.circular(12), child: Container(
        decoration: BoxDecoration(color: palette.surface,
          border: Border.all(color: palette.border)),
        child: SingleChildScrollView(scrollDirection: Axis.horizontal,
          child: DataTable(
            showCheckboxColumn: false,
            headingRowColor: WidgetStatePropertyAll(palette.subtle),
            columnSpacing: 22,
            horizontalMargin: 14,
            headingTextStyle: TextStyle(color: palette.ink,
              fontSize: 11, fontWeight: FontWeight.w800),
            dataTextStyle: TextStyle(color: palette.ink, fontSize: 13),
            columns: headers,
            rows: body,
          )),
      )),
    ]);
  }
}
