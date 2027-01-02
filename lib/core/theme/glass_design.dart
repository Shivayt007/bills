import '../shop_language.dart';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'app_theme.dart';

/// Shared visual layer. Business values and navigation live in their features.
abstract final class GlassColors {
  static const primary = Color(0xFF4F46E5);
  static const secondary = Color(0xFFC1B6FF);
  static const neutral = Color(0xFFAAAAAA);
  static const ink = Color(0xFF14313E);
  static const canvasTop = Color(0xFFF1EEFF);
  static const canvasBottom = Color(0xFFFBFAFF);
  static const pending = Color(0xFF97511B);
  static const received = Color(0xFF086B51);
  static const dueToday = Color(0xFF805B08);
}

class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key, required this.child});
  final Widget child;
  @override Widget build(BuildContext context) {
    return ColoredBox(color:AppPalette.of(context).canvas,child:child);
  }
}

class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child,
    this.padding = const EdgeInsets.all(18), this.blur = false,
    this.borderRadius = 16, this.onTap});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool blur;
  final double borderRadius;
  final VoidCallback? onTap;
  @override Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final shape = BorderRadius.circular(borderRadius);
    final surface = Container(padding: padding,
      decoration: BoxDecoration(
        borderRadius: shape,
        color:AppPalette.of(context).surface,
        border: Border.all(color:AppPalette.of(context).border),
        boxShadow:dark?null:const [BoxShadow(color:Color(0x080D3447),blurRadius:10,offset:Offset(0,3))]),
      child:Material(type:MaterialType.transparency,child:child));
    final content = blur ? ClipRRect(borderRadius: shape,
      child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 8,sigmaY: 8),child:surface)) : surface;
    if (onTap == null) return content;
    return Semantics(button:true,child:Material(color:Colors.transparent,
      child:InkWell(borderRadius:shape,onTap:onTap,child:content)));
  }
}

class GlassPillButton extends StatelessWidget {
  const GlassPillButton({super.key,required this.label,required this.onPressed,
    this.icon, this.secondary = false});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool secondary;
  @override Widget build(BuildContext context) {
    final content=Row(mainAxisSize:MainAxisSize.min,mainAxisAlignment:MainAxisAlignment.center,children:[
      if(icon!=null)...[Icon(icon,size:19),const SizedBox(width:8)],
      Flexible(child:ShopText(label,maxLines:1,overflow:TextOverflow.ellipsis))]);
    return secondary?OutlinedButton(onPressed:onPressed,child:content):FilledButton(onPressed:onPressed,child:content);
  }
}

enum GlassStatus { pending, received, dueToday }
class GlassStatusChip extends StatelessWidget {
  const GlassStatusChip({super.key,required this.status});
  final GlassStatus status;
  @override Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final label = switch(status) {
      GlassStatus.pending => 'Pending',
      GlassStatus.received => 'Received',
      GlassStatus.dueToday => 'Due Today',
    };
    final foreground = switch(status) {
      GlassStatus.pending => dark ? const Color(0xFFFFC18F) : GlassColors.pending,
      GlassStatus.received => dark ? const Color(0xFF7CE9BF) : GlassColors.received,
      GlassStatus.dueToday => dark ? const Color(0xFFFFD87E) : GlassColors.dueToday,
    };
    final background = foreground.withValues(alpha: dark ? .16 : .12);
    return Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:6),
      decoration:BoxDecoration(color:background,borderRadius:BorderRadius.circular(99),
        border:Border.all(color:foreground.withValues(alpha:.25))),
      child:ShopText(label,style:TextStyle(color:foreground,fontWeight:FontWeight.w800,fontSize:11)));
  }
}

class GlassBottomNavigation extends StatelessWidget {
  const GlassBottomNavigation({super.key,required this.index,required this.onSelected});
  final int index;
  final ValueChanged<int> onSelected;
  static const labels = ['Home','Bills','Customers','Inventory','More'];
  static const icons = [Icons.home_outlined,Icons.receipt_long_outlined,
    Icons.people_outline,Icons.inventory_2_outlined,Icons.grid_view_outlined];
  @override Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return DecoratedBox(decoration:BoxDecoration(border:Border(top:BorderSide(color:p.border))),
      child:NavigationBar(selectedIndex:index,onDestinationSelected:onSelected,
        elevation:0,backgroundColor:p.surface,indicatorColor:p.accent.withAlpha(32),
        destinations:[for(int i=0;i<labels.length;i++)NavigationDestination(
          icon:Icon(icons[i],color:p.muted),selectedIcon:Icon(icons[i],color:p.accent),label:labels[i])]));
  }
}

/// The site drawing scales with the card without requiring a bitmap.
class MidnightBalance extends StatelessWidget {
  const MidnightBalance({super.key,required this.label,required this.amount,this.footer});
  final String label,amount;
  final Widget? footer;
  @override Widget build(BuildContext context)=>Container(
    clipBehavior:Clip.antiAlias,
    decoration:BoxDecoration(borderRadius:BorderRadius.circular(22),
      border:Border.all(color:const Color(0xFF344C73)),
      gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,
        colors:[Color(0xFF203E70),Color(0xFF192E54),Color(0xFF101D37)])),
    child:CustomPaint(painter:const _BuildingLines(),child:Padding(
      padding:const EdgeInsets.all(20),
      child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        ShopText(label,style:const TextStyle(color:Colors.white,fontSize:16,fontWeight:FontWeight.w600)),
        const SizedBox(height:5),
        FittedBox(alignment:Alignment.centerLeft,fit:BoxFit.scaleDown,
          child:ShopText(amount,style:const TextStyle(fontSize:34,fontWeight:FontWeight.w700,
            color:Colors.white,letterSpacing:-1))),
        if(footer!=null)...[const SizedBox(height:14),footer!]
      ]))));
}

class _BuildingLines extends CustomPainter {
  const _BuildingLines();
  @override void paint(Canvas canvas,Size size){
    final w=size.width,h=size.height;
    final pen=Paint()..color=const Color(0x77CEC6FF)..strokeWidth=0.9;
    for(final offset in [0.0,.24]){
      final x=w*(.83+offset),y=h*(.16+offset);
      for(final side in [-1,1]){
        for(var i=0;i<=6;i++){
          final a=Offset(x+side*i*w*.052,y+i*h*.073);
          canvas.drawLine(a,Offset(a.dx,h),pen);
          canvas.drawLine(Offset(x,y+i*h*.18),Offset(x+side*w*.312,y+h*(.438+i*.18)),pen);
        }
      }
    }
  }
  @override bool shouldRepaint(_BuildingLines oldDelegate)=>false;
}
