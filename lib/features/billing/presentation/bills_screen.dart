import '../../column_box/data/column_box_repository.dart';
import '../../column_box/presentation/column_box_invoice_screen.dart';
import '../domain/billing_calculator.dart';
import 'bill_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/common.dart';
import '../../custom_bills/presentation/custom_bill_screen.dart';
import '../../column_box/presentation/column_box_bills_list_screen.dart';

class BillsScreen extends ConsumerStatefulWidget {
  const BillsScreen({super.key});
  @override ConsumerState<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends ConsumerState<BillsScreen> {
  final search = TextEditingController();
  String filter = 'Open',kind='Rental';
  @override void dispose() { search.dispose(); super.dispose(); }

  @override Widget build(BuildContext context) {
    final rental=ref.watch(billsProvider);
    final custom=ref.watch(customBillsProvider);
    final boxes=ref.watch(columnBoxBillsProvider);
    final bills=<Map<String,dynamic>>[
      if(kind=='All' || kind=='Rental') ...ref.watch(hydratedBillsProvider),
      if(kind=='All' || kind=='Custom')
        for(final b in custom.asData?.value??const <Map<String,dynamic>>[])
          if(b['converted_to_professional']!=true)
            {...b,'_kind':'Custom','pending':moneyRound((customBillTotal(b)-
              (b['payments'] as List? ?? []).fold<double>(0,(v,p)=>v+((p['amount'] as num?)??0))).clamp(0,double.infinity))},
      if(kind=='All' || kind=='Column')
        for(final b in boxes.asData?.value??[])
          {'_kind':'Column','bill_no':b.invoiceNo,'id':b.id,'name':b.customerName,
           'mobile':b.phone,'place':b.place,'created_at':b.createdAt,'pending':b.balanceDue,'status':b.status},
    ];
    final sources=[if(kind=='All'||kind=='Rental')rental,
      if(kind=='All'||kind=='Custom')custom,if(kind=='All'||kind=='Column')boxes];
    final query = search.text.toLowerCase();
    final rows = bills.where((bill) {
      final status = bill['status'] == 'closed' ? 'Closed' : 'Open';
      return (filter == 'All' || filter == status || (filter=='Pending'&&bill['pending']>0) || (filter=='Paid'&&bill['pending']==0)) &&
        '${bill['bill_no']} ${bill['name']} ${bill['mobile']} ${bill['place']}'
          .toLowerCase().contains(query);
    }).toList()..sort((a, b) => '${b['created_at'] ?? ''}'.compareTo('${a['created_at'] ?? ''}'));
    return Scaffold(
      appBar: AppBar(title: const Text('Bills'), actions: [
        PopupMenuButton<String>(tooltip:'Other bills', icon:const Icon(Icons.folder_open_outlined),
          onSelected:(type)=>Navigator.push(context,MaterialPageRoute(builder:(_)=>type=='custom'
            ? const CustomBillScreen() : const ColumnBoxBillsListScreen())),
          itemBuilder:(_)=>const [
            PopupMenuItem(value:'custom',child:Text('Custom bills')),
            PopupMenuItem(value:'column',child:Text('Column box bills'))]),
        IconButton(tooltip: 'Refresh bills', onPressed: () { ref.invalidate(billsProvider); ref.invalidate(customBillsProvider); ref.invalidate(columnBoxBillsProvider); },
          icon: const Icon(Icons.refresh_outlined)),
      ]),
      body: AppPageWidth(child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children:[for(final k in ['All','Rental','Custom','Column'])
              Expanded(child:TextButton(onPressed:()=>setState((){kind=k;filter=k=='Rental'?'Open':'All';}),
                style:TextButton.styleFrom(padding:const EdgeInsets.symmetric(horizontal:2),
                  backgroundColor:k==kind?AppPalette.of(context).subtle:null),
                child:FittedBox(child:Text(k,style:TextStyle(fontWeight:k==kind?FontWeight.w900:FontWeight.w500))))) ]),
            const SizedBox(height: AppSpace.xs),
            TextField(controller: search, onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(labelText: 'Search bills',
                hintText: 'Bill number, customer, mobile or site',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: search.text.isEmpty ? null : IconButton(
                  tooltip: 'Clear search', onPressed: () { search.clear(); setState(() {}); },
                  icon: const Icon(Icons.close))),
              ),
            const SizedBox(height: AppSpace.sm),
            SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
              for (final item in ['All', 'Pending','Paid',if(kind=='Rental') ...['Open','Closed']]) Padding(
                padding: const EdgeInsets.only(right: AppSpace.xs),
                child: ChoiceChip(label: Text(item), selected: filter == item,
                  onSelected: (_) => setState(() => filter = item))),
            ])),
            const SizedBox(height: AppSpace.sm),
            Text('${rows.length} ${rows.length == 1 ? 'bill' : 'bills'}',
              style: Theme.of(context).textTheme.bodySmall),
          ])),
        Expanded(child: sources.any((v)=>v.hasError)?const Center(child:Text('Could not load bills. Tap refresh.')):
          sources.any((v)=>v.isLoading)?const Center(child:CircularProgressIndicator()):rows.isEmpty
          ? const Center(child: EmptyState(title: 'No matching bills',
              description: 'Try another search or filter, or create a rental bill.'))
          : ListView.separated(key: ValueKey(filter),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
              itemCount: rows.length,
              itemBuilder: (context, index) => _BillRow(bill: rows[index],
                onTap: () {
                  final b=rows[index];
                  if(b['_kind']=='Column'){
                    Navigator.push(context,MaterialPageRoute(builder:(_)=>ColumnBoxInvoiceScreen(billId:b['id'])));
                  }else{
                    openBill(context,'${b['bill_no']}',isCustom:b['_kind']=='Custom');
                  }
                }),
              separatorBuilder: (_, _) => const SizedBox(height: AppSpace.xs))),
      ])),
    );
  }
}

class _BillRow extends StatelessWidget {
  const _BillRow({required this.bill, required this.onTap});
  final Map<String, dynamic> bill;
  final VoidCallback onTap;
  @override Widget build(BuildContext context) {
    final name = '${bill['name'] ?? 'Customer'}'.trim();
    final display = name.isEmpty ? 'Customer' : name;
    final closed = bill['status'] == 'closed';
    return Semantics(button: true, label: 'Open bill ${bill['bill_no']} for $display',
      child: AppSurface(child: InkWell(onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.card), child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.xxs),
          child: Row(children: [
            CircleAvatar(radius: 23, backgroundColor: AppPalette.of(context).subtle,
              child: Text(display[0].toUpperCase(), style: TextStyle(
                color: AppPalette.of(context).accent, fontWeight: FontWeight.w900))),
            const SizedBox(width: AppSpace.sm),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(display, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppSpace.xxs),
              Text('${bill['_kind']??'Rental'} #${bill['bill_no']} · ${bill['place'] ?? '—'}',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall),
            ])),
            const SizedBox(width: AppSpace.xs),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(moneyLabel(bill['pending'] ?? 0), maxLines: 1,
                style: TextStyle(fontWeight: FontWeight.w900,
                  color: closed ? AppPalette.of(context).muted : AppPalette.of(context).danger)),
              const SizedBox(height: AppSpace.xxs),
              StatusPill(label: closed ? 'CLOSED' : bill['pending']==0?'PAID':'OPEN',
                color: closed ? AppColors.gray : AppColors.green),
            ]),
          ]),
        ))),
    );
  }
}
