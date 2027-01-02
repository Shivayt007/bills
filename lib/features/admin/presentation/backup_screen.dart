import '../../../core/shop_language.dart';
import '../domain/recovery.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/common.dart';
import '../../billing/domain/billing_calculator.dart';
import '../../column_box/data/column_box_repository.dart';
import '../domain/backup_codec.dart';

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});
  @override ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool busy = false;
  String? message;

  void _show(String text) {
    if (!mounted) return;
    setState(() => message = text);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: ShopText(text)));
  }

  Future<void> _export() async {
    setState(() { busy = true; message = null; });
    try {
      final data = <String, List<Map<String, dynamic>>>{};
      for (final collection in storeKeys.keys) {
        data[collection] = await ref.read(billingRepositoryProvider).serverRows(collection);
      }
      final now = DateTime.now();
      final bytes = Uint8List.fromList(utf8.encode(BackupCodec.encode(data, now)));
      final fileName = 'SA-Traders-backup-${dateKey(now)}.json';
      final saved = await FilePicker.saveFile(fileName: fileName,
        dialogTitle: 'Save S.A Traders backup', bytes: bytes);
      if (saved != null) _show('Backup saved: $fileName');
    } catch (error) {
      _show('Could not export backup: $error');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget recoveryPanel(DailyRecovery recovery)=>ListenableBuilder(listenable:recovery,builder:(_,__)=>Card(child:Column(children:[
    SwitchListTile(title:const ShopText('Daily recovery copies'),subtitle:const ShopText('While online with the app open. Keeps three days on this phone. Uninstalling removes them. Export a copy before restoring.'),
      value:recovery.enabled,onChanged:busy||recovery.running?null:(v)=>recovery.run(enable:v)),
    if(recovery.running)const LinearProgressIndicator(),
    if(recovery.error!=null)ListTile(title:ShopText(recovery.error!),trailing:TextButton(onPressed:()=>recovery.run(),child:const ShopText('Retry'))),
    for(final file in recovery.files)ListTile(leading:const Icon(Icons.restore),title:ShopText(file.uri.pathSegments.last.split('.').first),
      trailing:TextButton(onPressed:busy?null:()async{
        try{
          final bytes=await file.readAsBytes();
          BackupCodec.decode(bytes);
          if(!mounted||!await ref.read(authRepositoryProvider).isAdmin())return;
          await FilePicker.saveFile(fileName:'SA-${file.uri.pathSegments.last}',bytes:bytes);
        }catch(_){_show('Could not export this copy');}
      },child:const ShopText('Export')))
  ])));

  Future<void> _import() async {
    setState(() { busy = true; message = null; });
    try {
      final selection = await FilePicker.pickFiles(type: FileType.custom,
        allowedExtensions: ['json'], allowMultiple: false, withData: true);
      if (selection == null || selection.files.isEmpty) return;
      final file = selection.files.single;
      final bytes = file.bytes ?? (file.path == null ? null : await File(file.path!).readAsBytes());
      if (bytes == null) throw const FormatException('Could not read the selected file.');
      final stores = BackupCodec.decode(bytes);
      if (!mounted) return;
      final count = stores.values.fold<int>(0, (total, rows) => total + rows.length);
      final approved = await showDialog<bool>(context: context, builder: (dialog) =>
        AlertDialog(
          title: const ShopText('Restore backup file?'),
          content: ShopText('File: ${file.name}\n\n$count records in '
            '${stores.length} collections. Existing records in these collections '
            'will be replaced. Export a current backup first if you need it.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false),
              child: const ShopText('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialog, true),
              child: const ShopText('Restore records')),
          ]));
      if (approved != true) return;
      final repo=ref.read(billingRepositoryProvider);
      final prior=<String,List<Map<String,dynamic>>>{};
      for(final store in stores.keys){prior[store]=await repo.serverRows(store);}
      final now=DateTime.now();
      final recoveryBytes=Uint8List.fromList(utf8.encode(BackupCodec.encode(prior,now)));
      BackupCodec.decode(recoveryBytes);
      final saved=await FilePicker.saveFile(fileName:'SA-before-restore-${now.millisecondsSinceEpoch}.json',
        dialogTitle:'Save recovery copy before restore',
        bytes:recoveryBytes);
      if(saved==null)return;
      if(!mounted||!await ref.read(authRepositoryProvider).isAdmin())return;
      await repo.replaceAll(stores,prior:prior);
      ref.invalidate(billsProvider);
      ref.invalidate(customBillsProvider);
      ref.invalidate(columnBoxBillsProvider);
      ref.invalidate(customersProvider);
      ref.invalidate(inventoryProvider);
      ref.invalidate(slipsProvider);
      ref.invalidate(challansProvider);
      ref.invalidate(settingsProvider);
      _show('Backup restored: $count records');
    } catch (error) {
      _show('Could not restore backup: $error');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const ShopText('Backup & restore')),
    body: AppPageWidth(child: ListView(padding: const EdgeInsets.all(18),
      children: [
        ShopText('Keep a copy of your business data',
          style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 10),
        ShopText('Save a JSON backup file to your phone or cloud storage. '
          'Select that file later to restore the same Firestore records.',
          style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 22),
        if(ref.watch(isAdminProvider).asData?.value==true&&ref.watch(authStateProvider).asData?.value!=null)
          recoveryPanel(ref.watch(recoveryProvider(ref.watch(authStateProvider).requireValue!.uid))),

        Card(child: Padding(padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ShopText('Export file', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const ShopText('Includes rental and column box bills, customers, custom bills, slips, '
              'challans, inventory, stock adjustments, expenses and settings.'),
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: busy ? null : _export,
              icon: const Icon(Icons.download_outlined),
              label: const ShopText('Save backup file')),
          ]))),
        const SizedBox(height: 12),
        Card(child: Padding(padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ShopText('Import file · Admin only', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const ShopText('Choose a S.A Traders .json backup. The app checks '
              'its records and shows a confirmation before replacing data.'),
            const SizedBox(height: 16),
            OutlinedButton.icon(onPressed: busy || ref.watch(isAdminProvider).asData?.value!=true ? null : _import,
              icon: const Icon(Icons.upload_file_outlined),
              label: const ShopText('Choose backup file')),
          ]))),
        if (busy) const Padding(padding: EdgeInsets.all(18),
          child: Center(child: CircularProgressIndicator())),
        if (message != null) Padding(padding: const EdgeInsets.only(top: 16),
          child: ShopText(message!)),
      ])));
}
