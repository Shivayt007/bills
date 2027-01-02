import '../shop_language.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _device = MethodChannel('sa/device');
const _key = 'shop-device-lock';
final _enabled = ValueNotifier(false);
bool _prompting = false;
Future<bool> _authenticate() async {
  if (_prompting) return false;
  _prompting = true;
  try {
    return await _device.invokeMethod<bool>('unlock') ?? false;
  } catch (_) {
    return false;
  } finally {
    _prompting = false;
  }
}

class DeviceLockSetting extends StatelessWidget {
  const DeviceLockSetting({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: _enabled,
    builder: (context, enabled, _) => SwitchListTile(
      title: const ShopText('Lock on this device'),
      subtitle: const ShopText('Biometrics or screen lock · Android 11+'),
      value: enabled,
      onChanged: (value) async {
        if (await _authenticate()) {
          final prefs = await SharedPreferences.getInstance();
          if (await prefs.setBool(_key,value)) _enabled.value = value;
        } else if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: ShopText('Unlock cancelled or unavailable. Check Android screen lock.')));
        }
      },
    ),
  );
}

class DeviceGuard extends StatefulWidget {
  const DeviceGuard({super.key,required this.child});
  final Widget child;
  @override State<DeviceGuard> createState()=>_GuardState();
}

class _GuardState extends State<DeviceGuard> with WidgetsBindingObserver {
  bool locked=true, offline=false, ready=false;
  Timer? timer;
  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
    check();
    timer=Timer.periodic(const Duration(seconds:15),(_)=>check());
  }
  Future<void> load() async {
    final prefs=await SharedPreferences.getInstance();
    if(!mounted)return;
    _enabled.value=prefs.getBool(_key)??false;
    setState((){ready=true;locked=_enabled.value;});
    if(locked)await unlock();
  }
  Future<void> unlock() async {
    if(await _authenticate() && mounted)setState(()=>locked=false);
  }
  Future<void> check() async {
    try {
      final online=await _device.invokeMethod<bool>('online');
      if(mounted && online==offline)setState(()=>offline=!offline);
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.paused && _enabled.value && !_prompting){
      FocusManager.instance.primaryFocus?.unfocus();
      setState(()=>locked=true);
    }
    if(state==AppLifecycleState.resumed)check();
  }
  @override void dispose(){
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  @override Widget build(BuildContext context)=>Stack(fit:StackFit.expand,children:[
    Offstage(offstage:locked,child:ExcludeFocus(excluding:locked,child:widget.child)),
    if(locked)Material(child:Center(child:ready?FilledButton.icon(
      onPressed:unlock,icon:const Icon(Icons.lock_outline),label:const ShopText('Unlock S.A Traders'))
      :const CircularProgressIndicator())),
    if(!locked && offline)Positioned(top:0,left:0,right:0,child:IgnorePointer(
      child:SafeArea(child:Align(alignment:Alignment.topCenter,child:Material(
        color:Colors.amber.shade100,borderRadius:BorderRadius.circular(12),
        child:const Padding(padding:EdgeInsets.symmetric(horizontal:10,vertical:2),
          child:ShopText('Offline · data may be outdated',style:TextStyle(fontSize:12,color:Colors.black87)))))))),
  ]);
}
