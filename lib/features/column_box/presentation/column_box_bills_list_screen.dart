import '../../../core/shop_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/glass_design.dart';
import '../data/column_box_repository.dart';
import '../domain/column_box_bill.dart';
import 'column_box_invoice_screen.dart';
import 'create_column_box_bill_screen.dart';

class ColumnBoxBillsListScreen extends ConsumerStatefulWidget {
  const ColumnBoxBillsListScreen({super.key});
  @override ConsumerState<ColumnBoxBillsListScreen> createState()=>_ListState();
}

class _ListState extends ConsumerState<ColumnBoxBillsListScreen> {
  final search=TextEditingController();
  @override void dispose() { search.dispose();super.dispose(); }

  Future<void> _delete(ColumnBoxBill bill) async {
    final confirm=await showDialog<bool>(context:context,builder:(dialog)=>AlertDialog(
      title:ShopText('Delete bill ${bill.invoiceNo}?'),
      content:ShopText('Delete bill ${bill.invoiceNo}? This cannot be undone after 5 seconds.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(dialog,false),child:const ShopText('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(dialog,true),child:const ShopText('Delete bill'))]));
    if (confirm!=true) return;
    try {
      await ref.read(columnBoxRepositoryProvider).delete(bill.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist:false,duration:const Duration(seconds:5),
        content:ShopText('${bill.invoiceNo} deleted'),
        action:SnackBarAction(label:'Undo',onPressed:() async {
          try { await ref.read(columnBoxRepositoryProvider).save(bill); }
          catch (_) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content:ShopText('Could not restore bill'))); }
        })));
    } catch(e) { if(mounted) ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content:ShopText('Could not delete bill: $e'))); }
  }

  @override Widget build(BuildContext context) {
    final bills=ref.watch(columnBoxBillsProvider);
    return GlassBackdrop(child:Scaffold(backgroundColor:Colors.transparent,
      appBar:AppBar(backgroundColor:Colors.transparent,title:const ShopText('Column box bills'),
        actions:[IconButton(tooltip:'New column box bill',icon:const Icon(Icons.add),
          onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>
            const CreateColumnBoxBillScreen())))]),
      body:Column(children:[Padding(padding:const EdgeInsets.all(16),
        child:TextField(controller:search,onChanged:(_)=>setState((){}),
          decoration:const InputDecoration(label:ShopText('Search by name or phone'),
            prefixIcon:Icon(Icons.search)))),
        Expanded(child:bills.when(loading:()=>const Center(child:CircularProgressIndicator()),
          error:(e,_)=>Center(child:ShopText('Could not load Column Box bills: $e')),
          data:(rows) {
            final q=search.text.trim().toLowerCase();
            final filtered=rows.where((b)=>('${b.customerName} ${b.phone}')
              .toLowerCase().contains(q)).toList();
            if(filtered.isEmpty) return const Center(child:ShopText('No Column Box bills found'));
            return ListView.separated(padding:const EdgeInsets.fromLTRB(16,0,16,100),
              itemCount:filtered.length,separatorBuilder:(_,_)=>const SizedBox(height:10),
              itemBuilder:(context,index) {
                final bill=filtered[index];
                return Dismissible(key:ValueKey(bill.id),direction:DismissDirection.endToStart,
                  background:Container(alignment:Alignment.centerRight,
                    padding:const EdgeInsets.only(right:24),color:AppPalette.of(context).danger,
                    child:const Icon(Icons.delete_outline,color:Colors.white)),
                  confirmDismiss:(_) async { await _delete(bill);return false; },
                  child:GlassCard(onTap:()=>Navigator.push(context,MaterialPageRoute(
                    builder:(_)=>ColumnBoxInvoiceScreen(billId:bill.id))),
                    child:Row(children:[Expanded(child:Column(
                      crossAxisAlignment:CrossAxisAlignment.start,children:[
                        ShopText(bill.invoiceNo,style:Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height:4),ShopText(bill.customerName),
                        ShopText('${bill.phone} · ${DateFormat('dd MMM yyyy').format(DateTime.parse(bill.createdAt).toLocal())}',
                          style:Theme.of(context).textTheme.bodySmall),
                      ])),IconButton(tooltip:'Delete Column Box bill',onPressed:()=>_delete(bill),icon:const Icon(Icons.delete_outline)),Flexible(child:Column(
                        crossAxisAlignment:CrossAxisAlignment.end,children:[
                          ShopText(boxCurrency(bill.grandTotal),style:const TextStyle(fontWeight:FontWeight.w900)),
                          const SizedBox(height:4),ShopText(bill.status.toUpperCase(),
                            style:TextStyle(fontSize:11,fontWeight:FontWeight.w800,
                              color:bill.status=='paid'?AppPalette.of(context).positive:
                                AppPalette.of(context).danger)),
                        ]))])));
              });
          }))]),
      floatingActionButton:FloatingActionButton.extended(
        onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>
          const CreateColumnBoxBillScreen())),icon:const Icon(Icons.add),
        label:const ShopText('New bill'))));
  }
}
