import '../../../core/shop_language.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/glass_design.dart';
import '../../../core/widgets/common.dart';
import '../domain/billing_calculator.dart';
import '../domain/history_corrections.dart';

class BillFormScreen extends ConsumerStatefulWidget {
  const BillFormScreen({super.key, this.initialBill});
  final Map<String, dynamic>? initialBill;
  @override
  ConsumerState<BillFormScreen> createState() => _BillFormScreenState();
}

class _BillFormScreenState extends ConsumerState<BillFormScreen> {
  final form = GlobalKey<FormState>();
  final c = <String, TextEditingController>{};
  DateTime start = DateTime.now();
  int days = 30;
  bool saving = false;
  late final Listenable estimateChanges;
  bool get editing => widget.initialBill != null;
  bool get hasHistory {
    final b = widget.initialBill;
    return b != null && ['payments', 'return_history', 'additional_history']
      .any((key) => (b[key] as List? ?? const []).isNotEmpty);
  }

  @override
  void initState() {
    super.initState();
    final b = widget.initialBill ?? const <String, dynamic>{};
    start = parseBillingDate(b['start_date']) ?? DateTime.now();
    days = (b['cycle_days'] as num?)?.toInt() ?? 30;
    final keys = <String>[
      'bill_no', 'name', 'mobile', 'place', 'advance_amount',
      'transport_up_trips', 'transport_up_charge', 'transport_down_trips',
      'transport_down_charge', 'loading_charge', 'unloading_charge',
      ...materialCatalog.expand((s) => [s.quantityField, s.rateField]),
      ...woodCatalog.expand((s) => [s.key, s.rateField]),
    ];
    for (final key in keys) {
      final spec = [...materialCatalog, ...woodCatalog]
        .where((s) => s.rateField == key).firstOrNull;
      c[key] = TextEditingController(text: b[key] == null
        ? (spec == null ? (['bill_no', 'name', 'mobile', 'place'].contains(key) ||
            woodCatalog.any((s) => s.key == key) ? '' : '0') : '${spec.defaultRate}')
        : '${b[key]}');
    }
    estimateChanges = Listenable.merge(c.values);
    if (!editing) _suggestNumber();
  }

  Future<void> _suggestNumber() async {
    try {
      final all = await ref.read(billingRepositoryProvider).all('bills');
      if (!mounted || c['bill_no']!.text.isNotEmpty) return;
      final used = all.map((b) => '${b['bill_no']}').toSet();
      var next = all.map((b) => int.tryParse('${b['bill_no']}') ?? 0)
        .fold<int>(0, (a, b) => a > b ? a : b) + 1;
      while (used.contains('$next')) next++;
      c['bill_no']!.text = '$next';
    } catch (_) { /* The user can enter a number if offline. */ }
  }

  @override
  void dispose() {
    scroll.dispose();
    for (final controller in c.values) { controller.dispose(); }
    super.dispose();
  }

  Widget _field(String key, String label, {bool number = false,
      bool decimal = false, String? hint, bool readOnly = false,
      IconData? icon}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final p = AppPalette.of(context);
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control),
      borderSide: BorderSide(color: p.border));
    return TextFormField(
      controller: c[key], readOnly: readOnly,
      keyboardType: number ? TextInputType.numberWithOptions(decimal: decimal)
        : key == 'mobile' ? TextInputType.phone : TextInputType.text,
      decoration: InputDecoration(label:ShopText(label), hintText: hint,
        prefixIcon: icon == null ? null : Icon(icon, color: p.accent, size: 20),
        filled: true, fillColor: dark ? const Color(0xAA272349)
          : const Color(0xD8FAF9FF),
        border: border, enabledBorder: border,
        focusedBorder: border.copyWith(borderSide: BorderSide(color: p.accent,width: 2))),
      validator: (v) {
        final value = v?.trim() ?? '';
        if (['bill_no', 'name'].contains(key) && value.isEmpty) return 'Required';
        if (number && value.isNotEmpty) {
          final parsed = decimal ? double.tryParse(value) : int.tryParse(value);
          if (parsed == null || !parsed.isFinite || parsed < 0) return 'Enter a valid number';
        }
        return null;
      },
    );
  }

  Widget _space(Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 12), child: child);

  Widget _section(String title, String subtitle, IconData icon,
      List<Widget> children, {bool blur = false}) {
    final p = AppPalette.of(context);
    return GlassCard(blur: blur, padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Container(padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: p.subtle,
            borderRadius: BorderRadius.circular(13)),
          child: Icon(icon, color: p.accent)), const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ShopText(title, style: Theme.of(context).textTheme.titleLarge),
            ShopText(subtitle, style: Theme.of(context).textTheme.bodySmall),
          ]))]),
        const SizedBox(height: 18), ...children,
      ]));
  }

  double get estimatedFirstCycle {
    final values = <String,dynamic>{};
    for (final spec in [...materialCatalog,...woodCatalog]) {
      values[spec.quantityField] = spec.key.startsWith('wood') || spec.key == 'runner'
        ? c[spec.key]!.text : int.tryParse(c[spec.quantityField]!.text) ?? 0;
      values[spec.rateField] = amount(spec.rateField);
    }
    for (final key in ['transport_up_trips','transport_down_trips']) {
      values[key] = int.tryParse(c[key]!.text) ?? 0;
    }
    for (final key in ['transport_up_charge','transport_down_charge',
        'loading_charge','unloading_charge']) {
      values[key] = amount(key);
    }
    return moneyRound(calculateRent(billQuantities(values),
      parseBillWood(values),values).rentTotal + transportTotal(values));
  }

  Future<void> _editRate(MaterialSpec spec) async {
    var draft = c[spec.rateField]!.text;
    final value = await showDialog<String>(context: context,builder: (dialog) =>
      AlertDialog(title: ShopText('${spec.label} rate'),
        content: TextFormField(initialValue: draft, onChanged: (v) => draft = v, autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: spec.key.startsWith('wood') || spec.key == 'runner'
            ? 'Rate per foot (₹)' : 'Rate per cycle (₹)')),
        actions: [TextButton(onPressed: () => Navigator.pop(dialog),
          child: const ShopText('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialog,draft.trim()),
            child: const ShopText('Save rate'))]));
    if (!mounted || value == null) return;
    final parsed = double.tryParse(value);
    if (parsed == null || !parsed.isFinite || parsed < 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: ShopText('Enter a valid non-negative rate.')));
      return;
    }
    c[spec.rateField]!.text = value;
  }

  Widget _quantityControl(MaterialSpec spec) {
    final controller = c[spec.quantityField]!;
    final p = AppPalette.of(context);
    void change(int delta) {
      final current = int.tryParse(controller.text) ?? 0;
      controller.text = '${(current + delta).clamp(0, 0x7fffffff)}';
    }
    return Container(height: 48, width: 136,
      decoration: BoxDecoration(color: p.subtle.withValues(alpha: .8),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.border)),
      child: Row(children: [
        SizedBox(width: 43, child: IconButton(
          tooltip: 'Remove one ${spec.label}', onPressed: () => change(-1),
          icon: const Icon(Icons.remove,size: 18),padding: EdgeInsets.zero)),
        Expanded(child: TextFormField(controller: controller,
          onTap:()=>controller.selection=TextSelection(baseOffset:0,extentOffset:controller.text.length),
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          style: TextStyle(color: p.ink,fontWeight: FontWeight.w900,fontSize: 17),
          decoration: const InputDecoration(isDense: true, filled: false,
            contentPadding: EdgeInsets.symmetric(vertical: 11),
            border: InputBorder.none,enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none),
          validator: (value) {
            final number = int.tryParse(value?.trim() ?? '');
            return number == null || number < 0 ? 'Invalid' : null;
          })),
        SizedBox(width: 43, child: IconButton(
          tooltip: 'Add one ${spec.label}', onPressed: () => change(1),
          icon: const Icon(Icons.add,size: 18),padding: EdgeInsets.zero)),
      ]));
  }

  Widget _materialRow(MaterialSpec spec) {
    final p = AppPalette.of(context);
    final rate = AnimatedBuilder(animation: c[spec.rateField]!,
      builder: (context, _) => ShopText('₹${c[spec.rateField]!.text} per cycle',
        maxLines: 1, overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.muted)));
    final details = Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
      ShopText(spec.label,maxLines:1,overflow:TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleMedium),
      InkWell(onTap: () => _editRate(spec),
        key: ValueKey('edit-rate-${spec.key}'),
        borderRadius: BorderRadius.circular(8),
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(mainAxisSize: MainAxisSize.min,children: [
            Flexible(child: rate),const SizedBox(width: 4),
            Icon(Icons.edit_outlined,size: 14,color: p.accent),
          ]))),
    ]);
    return Padding(padding: const EdgeInsets.only(bottom: 9),
      child: Container(padding: const EdgeInsets.symmetric(horizontal: 11,vertical: 9),
        decoration: BoxDecoration(color: p.subtle.withValues(alpha: .45),
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: p.border.withValues(alpha: .8))),
        child: LayoutBuilder(builder: (context, constraints) =>
          constraints.maxWidth < 270
            ? Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
                details,const SizedBox(height: 5),
                Align(alignment: Alignment.centerRight,child: _quantityControl(spec)),
              ])
            : Row(children: [
                Expanded(child: details),const SizedBox(width: 7),
                _quantityControl(spec),
              ]))));
  }

  Widget _expandSection(String title,String subtitle,IconData icon,
      List<Widget> children,{bool initiallyExpanded = false}) {
    final p = AppPalette.of(context);
    return GlassCard(padding: EdgeInsets.zero,
      child: Theme(data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(initiallyExpanded: initiallyExpanded,
          leading: Icon(icon,color: p.accent),
          title: ShopText(title,style: Theme.of(context).textTheme.titleMedium),
          subtitle: ShopText(subtitle,style: Theme.of(context).textTheme.bodySmall),
          childrenPadding: const EdgeInsets.fromLTRB(18,4,18,16),
          children: children)));
  }

  Widget _cycleChoices() => Wrap(spacing: 8,runSpacing: 8,
    children: [15,20,30,if (![15,20,30].contains(days)) days]
      .map((value) => ChoiceChip(label: ShopText('$value days'),
        selected: days == value,
        onSelected: hasHistory ? null : (_) => setState(() => days = value)))
      .toList());

  Widget _reviewSummary() {
    final p = AppPalette.of(context);
    return GlassCard(padding: const EdgeInsets.symmetric(horizontal: 17,vertical: 13),
      child: Row(children: [
        Expanded(child: ShopText('Estimated first cycle',
          style: Theme.of(context).textTheme.titleMedium)),
        AnimatedBuilder(animation: estimateChanges,
          builder: (context, _) => ShopText(moneyLabel(estimatedFirstCycle),
            style: Theme.of(context).textTheme.titleLarge?.copyWith(color: p.accent))),
      ]));
  }

  Future<void> _reviewAndSave() async {
    if (!form.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: ShopText('Check the highlighted bill details before continuing.')));
      return;
    }
    final warnings=<String>[];
    if(!editing){
      final stock=ref.read(inventoryProvider).asData?.value;
      final active=ref.read(hydratedBillsProvider).where((b)=>b['status']!='closed');
      if(stock==null||ref.read(billsProvider).asData==null){
        warnings.add('Inventory could not be verified');
      }else{
        for(final spec in materialCatalog){
          final qty=int.tryParse(c[spec.quantityField]!.text)??0;
          final total=stock.where((r)=>r['item']==spec.key).firstOrNull?['stock_qty'] as num?;
          final out=active.fold<int>(0,(v,b)=>v+(b['balance_qty'][spec.key] as int));
          if(qty>0&&(total==null||qty>total-out))warnings.add('${spec.label} · ${total==null?'stock unknown':'${total-out} available'}');
        }
      }
    }
    final total = estimatedFirstCycle;
    final confirm = await showModalBottomSheet<bool>(context: context,
      showDragHandle: true,isScrollControlled: true,
      builder: (sheet) => SafeArea(child: Padding(
        padding: EdgeInsets.fromLTRB(22,10,22,
          MediaQuery.viewInsetsOf(sheet).bottom + 24),
        child: SingleChildScrollView(child:Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,children: [
            ShopText(editing ? 'Review changes' : 'Review rental bill',
              style: Theme.of(sheet).textTheme.headlineMedium),
            const SizedBox(height: 17),
            ShopText('Bill #${c['bill_no']!.text.trim()}  ·  ${c['name']!.text.trim()}',
              style: Theme.of(sheet).textTheme.titleMedium),
            const SizedBox(height: 7),
            ShopText('Starts ${displayDate(start)}  ·  $days-day cycle'),
            const SizedBox(height: 7),
            ShopText('Estimated first cycle: ${moneyLabel(total)}',
              style: Theme.of(sheet).textTheme.titleLarge),
            const SizedBox(height: 13),
            if(warnings.isNotEmpty)ShopText(warnings.join('\n'),style:TextStyle(color:AppPalette.of(sheet).danger)),
            ShopText('Payments, returns and additions stay attached to the bill when editing.',
              style: Theme.of(sheet).textTheme.bodySmall),
            const SizedBox(height: 20),
            GlassPillButton(label: editing ? 'Save changes' : 'Create bill',
              icon: Icons.check,onPressed: () => Navigator.pop(sheet,true)),
          ])))));
    if (confirm == true && mounted) await save();
  }

  int step=0;
  bool wood=false;
  final expanded=<String>{};
  final scroll=ScrollController();
  String get draftKey=>'rental-draft-${ref.read(authRepositoryProvider).currentUser!.uid}';

  Future<void> draft(bool restore)async{
    try{
      final prefs=await SharedPreferences.getInstance();
      if(!mounted)return;
      final key=draftKey;
      if(restore){
        final text=prefs.getString(key);
        if(text==null){notify('No draft saved on this device');return;}
        final data=jsonDecode(text) as Map;
        final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
          title:const ShopText('Load saved draft?'),content:const ShopText('This replaces the current form.'),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const ShopText('Cancel')),
            FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const ShopText('Load'))]));
        if(!mounted||ok!=true)return;
        setState((){
          for(final e in c.entries){e.value.text=data['fields'][e.key]??e.value.text;}
          days=data['days'];start=DateTime.parse(data['start']);step=0;
        });
      }else{
        final saved=await prefs.setString(key,jsonEncode({'fields':{for(final e in c.entries)e.key:e.value.text},
          'days':days,'start':start.toIso8601String()}));
        if(mounted)notify(saved?'Draft saved on this device':'Could not save draft');
      }
    }catch(e){if(mounted)notify('Draft unavailable: $e');}
  }
  void notify(String text)=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:ShopText(text)));

  double amount(String key){
    final n=double.tryParse(c[key]!.text);
    return n!=null&&n.isFinite&&n>=0?n:0;
  }
  RentBreakdown get rent{
    final values=<String,dynamic>{for(final e in c.entries)e.key:e.value.text};
    for(final s in [...materialCatalog,...woodCatalog]){
      values[s.rateField]=amount(s.rateField);
    }
    return calculateRent(billQuantities(values),parseBillWood(values),values);
  }
  Widget line(String title,String value)=>Padding(padding:const EdgeInsets.symmetric(vertical:6),
    child:Row(children:[Expanded(child:ShopText(title)),const SizedBox(width:8),
      Flexible(child:ShopText(value,textAlign:TextAlign.right,style:const TextStyle(fontWeight:FontWeight.w800)))]));
  Widget timber(MaterialSpec spec){
    final open=expanded.contains(spec.key);
    final p=AppPalette.of(context);
    return Padding(padding:const EdgeInsets.only(bottom:10),child:GlassCard(
      padding:const EdgeInsets.all(12),child:Column(children:[
        ListTile(contentPadding:EdgeInsets.zero,
          leading:CustomPaint(size:const Size(44,40),painter:_Timber(spec.key=='runner')),
          title:ShopText(spec.label),subtitle:AnimatedBuilder(animation:c[spec.rateField]!,builder:(_,__)=>ShopText('₹${amount(spec.rateField)}/ft')),
          trailing:Icon(open?Icons.expand_less:Icons.add_circle_outline,color:p.accent),
          onTap:()=>setState((){if(open){expanded.remove(spec.key);}else{expanded.add(spec.key);}})),
        if(open)...[
          Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Expanded(flex:3,child:TextFormField(key:ValueKey(spec.key),controller:c[spec.key],
              autocorrect:false,enableSuggestions:false,
              decoration:const InputDecoration(label:ShopText('Feet × pieces'),hintText:'6*7+7*5'))),
            const SizedBox(width:8),
            Expanded(flex:2,child:_field(spec.rateField,'₹ / ft',number:true,decimal:true)),
          ]),
          const SizedBox(height:12),
          AnimatedBuilder(animation:estimateChanges,builder:(_,__){
            final row=rent.woodLines.firstWhere((r)=>r['key']==spec.key);
            return line("${row['pieces']} pcs · ${row['total_feet']} ft",moneyLabel(row['amount']));
          })
        ]else if(parseWoodSizes(c[spec.key]!.text).isNotEmpty)ShopText(c[spec.key]!.text),
      ])));
  }
  Widget trip(String key, String label) {
    final p = AppPalette.of(context);
    final qty = 'transport_${key}_trips';
    final rate = 'transport_${key}_charge';
    final outbound = key == 'up';
    final color = outbound ? p.accent : p.positive;
    final counter = _quantityControl(MaterialSpec(key, label, qty, rate, 0));
    final price = _field(rate, '₹ / trip', number: true, decimal: true);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(padding: const EdgeInsets.all(14), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            CircleAvatar(radius: 18, backgroundColor: color.withAlpha(28),
              child: Icon(outbound ? Icons.local_shipping_outlined : Icons.assignment_return_outlined,
                color: color, size: 20)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ShopText(label, style: Theme.of(context).textTheme.titleMedium),
              ShopText(outbound ? 'Shop to site' : 'Site to shop',
                style: Theme.of(context).textTheme.bodySmall),
            ])),
            Flexible(child: AnimatedBuilder(animation: estimateChanges,
              builder: (_, __) => FittedBox(fit: BoxFit.scaleDown,
                child: ShopText(moneyLabel(amount(qty) * amount(rate)),
                  key: ValueKey('subtotal-$key'),
                  style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.w700))))),
          ]),
          const SizedBox(height: 18),
          LayoutBuilder(builder: (context, size) {
            if (size.maxWidth < 244 || MediaQuery.textScalerOf(context).scale(14) > 18) {
              return Column(children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [const Flexible(child: ShopText('Trips')), counter]),
                const SizedBox(height: 14),
                price,
              ]);
            }
            return Row(children: [
              Column(children: [counter, const SizedBox(height: 3),
                ShopText('Trips', style: Theme.of(context).textTheme.bodySmall)]),
              const SizedBox(width: 12),
              Expanded(child: price),
            ]);
          }),
        ],
      )),
    );
  }
  Widget breakdown()=>AnimatedBuilder(animation:estimateChanges,builder:(_,__){
    final trips=amount('transport_up_trips')*amount('transport_up_charge')+
      amount('transport_down_trips')*amount('transport_down_charge');
    return GlassCard(child:Column(children:[
      line('Materials',moneyLabel(rent.rentTotal)),line('Transport',moneyLabel(trips)),
      line('Handling',moneyLabel(amount('loading_charge')+amount('unloading_charge'))),
      const Divider(),line('First cycle total',moneyLabel(estimatedFirstCycle)),
      line('Refundable deposit',moneyLabel(amount('advance_amount')))
    ]));
  });
  Future<void> pickCustomer()async{
    final rows=await ref.read(billsProvider.future).catchError((Object _)=><Map<String,dynamic>>[]);
    if(!mounted)return;
    final choices=<String,Map<String,dynamic>>{};
    for(final b in rows){
      final key=jsonEncode([for(final k in ['name','mobile','place'])"${b[k]??''}"]);
      choices[key]=b;
    }
    var query='';
    final row=await showModalBottomSheet<Map<String,dynamic>>(context:context,isScrollControlled:true,
      useSafeArea:true,showDragHandle:true,builder:(sheet)=>StatefulBuilder(builder:(_,update){
        final matches=choices.entries.where((e)=>e.key.toLowerCase().contains(query)).toList();
        return Padding(padding:EdgeInsets.only(bottom:MediaQuery.viewInsetsOf(sheet).bottom),
          child:FractionallySizedBox(heightFactor:.8,child:Column(children:[
            Padding(padding:const EdgeInsets.all(16),child:TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Name, mobile or site'),
              onChanged:(v)=>update(()=>query=v.trim().toLowerCase()))),
            if(matches.isEmpty)const ShopText('No customers available'),
            Expanded(child:ListView.builder(itemCount:matches.length,itemBuilder:(_,i){
              final b=matches[i].value;
              return ListTile(title:ShopText("${b['name']??''}"),subtitle:ShopText("${b['mobile']??''} · ${b['place']??''}"),onTap:()=>Navigator.pop(sheet,b));
            }))
          ])));
      }));
    if(row!=null&&mounted){
      for(final k in ['name','mobile','place']){c[k]!.text="${row[k]??''}";}
    }
  }
  void go(int next){
    FocusScope.of(context).unfocus();
    if(next>step){
      if(!form.currentState!.validate())return;
      if(step==1){
        for(final s in materialCatalog){
          if((int.tryParse(c[s.quantityField]!.text)??-1)<0){
            setState(()=>wood=false);notify('Check ${s.label} quantity');return;
          }
        }
        for(final s in woodCatalog){
          final input=c[s.key]!.text.trim();
          final rate=double.tryParse(c[s.rateField]!.text);
          if(!validWoodEntry(input)||rate==null||!rate.isFinite||rate<0){
            setState((){wood=true;expanded.add(s.key);});
            notify('Check ${s.label}. Use feet * pieces, e.g. 6*7+7*5, and a valid rate.');return;
          }
        }
      }
    }
    if(scroll.hasClients)scroll.jumpTo(0);
    setState(()=>step=next);
  }

  @override Widget build(BuildContext context){
    final p=AppPalette.of(context);
    LanguageUpdates.watch(context);
    const steps=['Customer','Materials','Charges','Review'];
    return PopScope(canPop:step==0&&!saving,onPopInvokedWithResult:(didPop,result){
      if(!didPop&&step>0&&!saving)go(step-1);
    },child:GlassBackdrop(child:Scaffold(backgroundColor:Colors.transparent,
      appBar:AppBar(backgroundColor:Colors.transparent,
        leading:BackButton(onPressed:saving?null:(){if(step>0){go(step-1);}else{Navigator.maybePop(context);}}),
        title:FittedBox(fit:BoxFit.scaleDown,child:ShopText(editing?"Edit bill #${widget.initialBill!['bill_no']}":'New rental bill')),
        actions:editing?[]:[
          TextButton(onPressed:saving?null:()=>draft(false),child:const ShopText('Save draft')),
          IconButton(tooltip:'Load draft',onPressed:saving?null:()=>draft(true),icon:const Icon(Icons.restore))
        ]),
      bottomNavigationBar:SafeArea(top:false,child:Padding(padding:const EdgeInsets.fromLTRB(16,6,16,12),
        child:Column(mainAxisSize:MainAxisSize.min,children:[
          if(step==2)AnimatedBuilder(animation:estimateChanges,builder:(_,__)=>line('First cycle estimate',moneyLabel(estimatedFirstCycle))),
          if(step==1)AnimatedBuilder(animation:estimateChanges,builder:(_,__)=>wood?
            line('Wood subtotal',moneyLabel(rent.woodTotal)):_reviewSummary()),
          const SizedBox(height:6),
          SizedBox(width:double.infinity,child:FilledButton.icon(
            onPressed:saving?null:(){if(step==3){_reviewAndSave();}else{go(step+1);}},
            icon:const Icon(Icons.arrow_forward),label:ShopText(saving?'Saving…':
              ['Continue to materials','Continue to charges','Review bill',editing?'Review changes':'Create bill'][step])))
        ]))),
      body:Form(key:form,child:SingleChildScrollView(controller:scroll,padding:const EdgeInsets.fromLTRB(16,10,16,24),
        child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Row(children:[for(int i=0;i<4;i++)Expanded(child:Container(height:5,margin:const EdgeInsets.symmetric(horizontal:3),
            decoration:BoxDecoration(color:i<=step?p.accent:p.border,borderRadius:BorderRadius.circular(4))))]),
          const SizedBox(height:12),
          ShopText(languages.mode(Output.app)==Lang.tamil?'${step+1} / 4 · ${tr(steps[step])}':'Step ${step+1} of 4 · ${steps[step]}',style:Theme.of(context).textTheme.titleMedium),
          const SizedBox(height:18),
          if(step==0)...[
          _section('Bill & customer','Identity and site details',
            Icons.receipt_long_outlined,[
              _space(_field('bill_no','Bill number',readOnly: editing,
                icon: Icons.tag)),
              if(!editing)Align(alignment:Alignment.centerLeft,child:TextButton.icon(
                icon:const Icon(Icons.person_search_outlined),label:const ShopText('Use existing customer'),
                onPressed:pickCustomer)),
              _space(_field('name','Customer name',icon: Icons.person_outline)),
              _space(_field('mobile','Mobile number',icon: Icons.call_outlined)),
              _field('place','Site / place',icon: Icons.location_on_outlined),
              if (editing) Padding(padding: const EdgeInsets.only(top: 9),
                child: ShopText('Bill number stays fixed so its payment history remains linked.',
                  style: Theme.of(context).textTheme.bodySmall)),
            ],blur: true),
          const SizedBox(height: 14),
          _section('Rental period','Start date and cycle',
            Icons.calendar_month_outlined,[
              _space(GlassPillButton(secondary: true,
                icon: Icons.calendar_today_outlined,
                label: 'Start date  ·  ${displayDate(start)}',
                onPressed: hasHistory ? null : () async {
                  final date = await showDatePicker(context: context,
                    initialDate: start,firstDate: DateTime(2000),lastDate: DateTime(2100));
                  if (date != null) setState(() => start = date);
                })),
              _cycleChoices(),
              if (hasHistory) Padding(padding: const EdgeInsets.only(top: 10),
                child: ShopText('Date and cycle are locked after payment or material activity.',
                  style: Theme.of(context).textTheme.bodySmall)),
            ]),
          const SizedBox(height: 14),

          ]else if(step==1)...[
            SegmentedButton<bool>(segments:const [ButtonSegment(value:false,label:ShopText('Equipment')),
              ButtonSegment(value:true,label:ShopText('Wood & runner'))],selected:{wood},showSelectedIcon:false,
              onSelectionChanged:(v)=>setState(()=>wood=v.first)),
            const SizedBox(height:16),
            if(wood)...woodCatalog.map(timber) else ...materialCatalog.map(_materialRow),
          ]else if(step==2)...[
            const SectionTitle('Transport'),
            trip('up','Outbound'),trip('down','Inbound'),
            GlassCard(padding: const EdgeInsets.all(14), child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ShopText('Handling', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(child: _field('loading_charge','Loading ₹',number:true,decimal:true)),
                  const SizedBox(width: 10),
                  Expanded(child: _field('unloading_charge','Unloading ₹',number:true,decimal:true)),
                ]),
                const Divider(height: 32),
                ShopText('Refundable deposit', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 16),
                _field('advance_amount','Deposit ₹',number:true,decimal:true),
                const SizedBox(height: 6),
                ShopText('Kept separate from rent.', style: Theme.of(context).textTheme.bodySmall),
              ])),
            const SizedBox(height:16),breakdown(),
          ]else ...[
            GlassCard(child:Column(children:[
              line("Bill #${c['bill_no']!.text}",c['name']!.text),
              line(c['place']!.text,c['mobile']!.text),
              line(displayDate(start),'$days days'),
              for(final r in rent.materialLines)if(r['qty']>0)line("${r['label']} × ${r['qty']}",moneyLabel(r['amount'])),
              for(final r in rent.woodLines)if(r['pieces']>0)line("${r['label']} · ${r['text']}",moneyLabel(r['amount'])),
            ])),
            const SizedBox(height:14),breakdown(),
          ]
        ]))))));
  }
  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      final repo = ref.read(billingRepositoryProvider);
      final number = c['bill_no']!.text.trim();
      final original = widget.initialBill;
      final existing = editing ? await repo.get('bills', '${original!['bill_no']}') : null;
      if (editing && existing == null) throw StateError('Bill no longer exists. Reopen it.');
      if (!editing) {
        final duplicate = await repo.get('bills', number);
        final inCollection = (await repo.all('bills'))
          .any((b) => '${b['bill_no']}'.trim() == number);
        if (duplicate != null || inCollection) throw StateError('Bill #$number already exists. Choose another number.');
      }
      final now = DateTime.now().toUtc();
      final bill = <String, dynamic>{
        ...?existing, 'bill_no': number, 'name': c['name']!.text.trim(),
        'mobile': c['mobile']!.text.trim(), 'place': c['place']!.text.trim(),
        'start_date': dateKey(DateTime.utc(start.year, start.month, start.day)),
        'cycle_days': days,
        for (final key in ['advance_amount','transport_up_charge','transport_down_charge',
            'loading_charge','unloading_charge']) key: double.tryParse(c[key]!.text) ?? 0,
        for (final key in ['transport_up_trips','transport_down_trips']) key: int.tryParse(c[key]!.text) ?? 0,
        if (!editing) ...{
          'status':'open', 'payments':<Map<String,dynamic>>[],
          'payment_audit':<Map<String,dynamic>>[],
          'return_history':<Map<String,dynamic>>[],
          'additional_history':<Map<String,dynamic>>[],
          'created_date':dateKey(shopDay(now)), 'created_at':now.toIso8601String(),
          'created_by':ref.read(authRepositoryProvider).currentUser?.email ?? '',
        },
      };
      for (final s in materialCatalog) {
        bill[s.quantityField] = int.tryParse(c[s.quantityField]!.text) ?? 0;
        bill[s.rateField] = double.tryParse(c[s.rateField]!.text) ?? s.defaultRate;
      }
      for (final s in woodCatalog) {
        bill[s.key] = c[s.key]!.text.trim();
        bill[s.rateField] = double.tryParse(c[s.rateField]!.text) ?? s.defaultRate;
      }
      if (editing) {
        final freshHasHistory = ['payments','return_history','additional_history']
          .any((key) => (existing![key] as List? ?? const []).isNotEmpty);
        if (freshHasHistory && (bill['start_date'] != existing!['start_date'] ||
            bill['cycle_days'] != existing['cycle_days'])) {
          throw StateError('Rental dates changed while this bill was open. Reopen and try again.');
        }
        validateMaterialLedger(bill);
        final hydrated = hydrateRentalBill(bill, today:shopDay(now));
        if ((hydrated['total_paid'] as num) > (hydrated['total_due'] as num) + .001) {
          throw StateError('The updated bill total is below payments already received.');
        }
        bill['bill_audit'] = [...historyRows(existing!['bill_audit']), {
          'action':'edited', 'at':now.toIso8601String(),
          'by':ref.read(authRepositoryProvider).currentUser?.email ?? '',
        }];
      }
      await repo.checkedWrite('bills', existing, bill);
      if (!editing && bill['mobile'] != '' && await repo.get('customers',bill['mobile'])==null) {
        await repo.checkedWrite('customers', null, {
          'mobile':bill['mobile'],
          'customer_id':'CUST${(await repo.nextSequence('customer_seq')).toString().padLeft(5,'0')}',
          'name':bill['name'], 'place':bill['place'],
          'created_at':now.toIso8601String(),
        });
      }
      if(!mounted)return;
      if(!editing){
        try{
          final key=draftKey;
          final prefs=await SharedPreferences.getInstance();
          final raw=prefs.getString(key);
          if(raw!=null&&jsonDecode(raw)['fields']['bill_no']==number)await prefs.remove(key);
        }catch(_){}
      }
      if(!mounted)return;
      ref.invalidate(billsProvider);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: ShopText('Could not save bill: $error')));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }
}

class _Timber extends CustomPainter{
  const _Timber(this.runner);
  final bool runner;
  @override void paint(Canvas canvas,Size size){
    canvas.translate(2,24);
    canvas.scale(size.width/46,runner ? 0.58 : 1.0);
    void face(List<Offset> points,int color)=>canvas.drawPath(Path()..addPolygon(points,true),Paint()..color=Color(color));
    face(const [Offset.zero,Offset(31,-18),Offset(42,-13),Offset(11,5)],0xfff4c58b);
    face(const [Offset.zero,Offset(11,5),Offset(11,14),Offset(0,9)],0xffbb7540);
    face(const [Offset(11,5),Offset(42,-13),Offset(42,-4),Offset(11,14)],0xff925528);
    for(final i in [3.0,6.0])canvas.drawLine(Offset(i,i/2),Offset(31+i,-18+i/2),Paint()..color=const Color(0x99b86e32));
  }
  @override bool shouldRepaint(_Timber old)=>old.runner!=runner;
}
