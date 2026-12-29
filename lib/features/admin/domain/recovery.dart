import '../../auth/data/auth_repository.dart';
import '../../billing/data/billing_repository.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants.dart';
import '../../../core/providers.dart';
import '../../billing/domain/billing_calculator.dart';
import 'backup_codec.dart';

class RecoveryFiles {
  RecoveryFiles(this.dir);
  final Directory dir;
  Future<List<File>> list()async{
    if(!await dir.exists())return [];
    final files=await dir.list().where((f)=>f is File&&f.path.endsWith('.json')).cast<File>().toList();
    return files..sort((a,b)=>b.path.compareTo(a.path));
  }
  Future<void> save(String day,List<int> bytes)async{
    final data=BackupCodec.decode(bytes);
    if(!storeKeys.keys.every(data.containsKey))throw const FormatException('Incomplete backup');
    await dir.create(recursive:true);
    final file=File('${dir.path}/$day.json');
    final temp=File('${file.path}.tmp');
    await temp.writeAsBytes(bytes,flush:true);
    await temp.rename(file.path);
    for(final old in (await list()).skip(3)){await old.delete();}
  }
}

class DailyRecovery extends ChangeNotifier {
  DailyRecovery(this.uid);
  final String uid;
  bool enabled=false,running=false;
  List<File> files=[];
  String? error;
  String get key=>'recovery.v1.$uid';
  Future<void> run({bool? enable})async{
    if(running)return;
    running=true;
    error=null;
    notifyListeners();
    try{
      final prefs=await SharedPreferences.getInstance();
      if(enable!=null&&!await prefs.setBool(key,enable))throw StateError('Settings unavailable');
      enabled=prefs.getBool(key)??false;
      if(!enabled&&enable==null)return;
      final root=await const MethodChannel('sa/recovery').invokeMethod<String>('directory');
      final storage=RecoveryFiles(Directory('$root/recovery-${base64Url.encode(utf8.encode(uid))}'));
      files=await storage.list();
      final day=dateKey(shopDay());
      if(!enabled||files.any((f)=>f.path.endsWith('/$day.json')))return;
      final data=<String,List<Map<String,dynamic>>>{};
      for(final store in storeKeys.keys){
        if(auth.currentUser?.uid!=uid)return;
        data[store]=await repository.serverRows(store);
      }
      if(auth.currentUser?.uid!=uid)return;
      await storage.save(day,utf8.encode(BackupCodec.encode(data,DateTime.now())));
      files=await storage.list();
    }catch(_){error='Backup unavailable. Check sync, connection and storage, then retry.';}
    finally{running=false;notifyListeners();}
  }
  late final AuthRepository auth;
  late final BillingRepository repository;
}

final recoveryProvider=Provider.family<DailyRecovery,String>((ref,uid)=>DailyRecovery(uid)
 ..auth=ref.watch(authRepositoryProvider)
 ..repository=ref.watch(billingRepositoryProvider));

class RecoveryHost extends ConsumerStatefulWidget {
 const RecoveryHost({super.key,required this.child,required this.uid});
 final Widget child;
 final String uid;
 @override ConsumerState<RecoveryHost> createState()=>_RecoveryHostState();
}
class _RecoveryHostState extends ConsumerState<RecoveryHost>{
 late final AppLifecycleListener listener;
 late final Timer timer;
 void check(){
   if(mounted&&ref.read(isAdminProvider).asData?.value==true){
     unawaited(ref.read(recoveryProvider(widget.uid)).run());
   }
 }
 @override void initState(){
   super.initState();
   listener=AppLifecycleListener(onResume:check);
   timer=Timer.periodic(const Duration(hours:1),(_){
     if(WidgetsBinding.instance.lifecycleState==AppLifecycleState.resumed)check();
   });
   WidgetsBinding.instance.addPostFrameCallback((_)=>check());
 }
 @override void dispose(){timer.cancel();listener.dispose();super.dispose();}
 @override Widget build(BuildContext context){
   ref.listen(isAdminProvider,(_,next){if(next.asData?.value==true)check();});
   return widget.child;
 }
}
