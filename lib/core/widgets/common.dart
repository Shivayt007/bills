import '../shop_language.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';

String moneyLabel(num value) => NumberFormat.currency(locale:'en_IN',symbol:'₹',decimalDigits:2).format(value);

/// Presentation only. Keep ISO date keys in Firestore and date comparisons.
String displayDate(Object? value) {
  if (value == null || '$value'.trim().isEmpty) return '—';
  if (value is DateTime) return DateFormat('dd MMM yyyy').format(value);
  final date = DateTime.tryParse('$value');
  return date == null ? '$value' : DateFormat('dd MMM yyyy').format(date);
}

class AppPageWidth extends StatelessWidget {
  const AppPageWidth({super.key, required this.child, this.maxWidth = 760});
  final Widget child;
  final double maxWidth;
  @override Widget build(BuildContext context) => Align(alignment: Alignment.topCenter,
    child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child));
}

class AppSurface extends StatelessWidget {
  const AppSurface({super.key, required this.child,
    this.padding = const EdgeInsets.all(AppSpace.md), this.shadow = false});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool shadow;
  @override Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(color: AppPalette.of(context).surface,
      borderRadius: BorderRadius.circular(AppRadius.card),
      border: Border.all(color: AppPalette.of(context).border),
      boxShadow: shadow && Theme.of(context).brightness == Brightness.light ? AppShadows.card : null), child: child);
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, this.color = AppColors.teal, this.icon});
  final String label;
  final Color color;
  final IconData? icon;
  @override Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: (Theme.of(context).brightness == Brightness.dark ? AppPalette.of(context).subtle : color.withValues(alpha: .1)), borderRadius: BorderRadius.circular(99)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      if (icon != null) ...[Icon(icon, size: 14, color: Theme.of(context).brightness == Brightness.dark ? AppPalette.of(context).ink : color), const SizedBox(width: 4)],
      ShopText(label, style: TextStyle(color: Theme.of(context).brightness == Brightness.dark ? AppPalette.of(context).ink : color, fontSize: 11, fontWeight: FontWeight.w800)),
    ]));
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title,{super.key,this.trailing}); final String title; final Widget? trailing;
  @override Widget build(BuildContext context)=>Container(margin:const EdgeInsets.symmetric(vertical:8),padding:const EdgeInsets.all(10),decoration:BoxDecoration(color:sectionTint(title,context),borderRadius:BorderRadius.circular(12)),child:Row(children:[Expanded(child:ShopText(title,style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.w600))),if(trailing!=null)trailing!]));
}
class StatCard extends StatelessWidget {
  const StatCard({super.key,required this.label,required this.value,required this.icon,this.color=AppColors.teal}); final String label,value; final IconData icon; final Color color;
  @override Widget build(BuildContext context)=>AppSurface(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[Icon(icon,color:Theme.of(context).brightness==Brightness.dark?(color==AppColors.green?AppPalette.of(context).positive:AppPalette.of(context).accent):color),const SizedBox(height:AppSpace.sm),FittedBox(fit:BoxFit.scaleDown,alignment:Alignment.centerLeft,child:ShopText(value,maxLines:1,style:Theme.of(context).textTheme.titleLarge)),const SizedBox(height:AppSpace.xxs),ShopText(label,maxLines:2,style:Theme.of(context).textTheme.bodySmall)]));
}
class EmptyState extends StatelessWidget { const EmptyState({super.key,required this.title,required this.description,this.icon=Icons.inbox_outlined}); final String title,description; final IconData icon; @override Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.all(AppSpace.xl),child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(icon,size:42,color:AppPalette.of(context).accent),const SizedBox(height:AppSpace.sm),ShopText(title,textAlign:TextAlign.center,style:Theme.of(context).textTheme.titleMedium),const SizedBox(height:AppSpace.xs),ShopText(description,textAlign:TextAlign.center,style:Theme.of(context).textTheme.bodySmall)])); }
class PillAction extends StatelessWidget { const PillAction({super.key,required this.label,required this.icon,required this.onPressed}); final String label; final IconData icon; final VoidCallback onPressed; @override Widget build(BuildContext context)=>FilledButton.tonalIcon(onPressed:onPressed,icon:Icon(icon),label:ShopText(label)); }

Color sectionTint(String name,[BuildContext? context]){
  final s=name.toLowerCase();
  final color=s.contains('outstanding')||s.contains('attention')?const Color(0xfffef2f2):
    s.contains('pay')||s.contains('collection')||s.contains('finance')?const Color(0xffecfdf5):
    s.contains('return')||s.contains('material')||s.contains('stock')?const Color(0xfffff7ed):
    s.contains('customer')?const Color(0xffeff6ff):
    s.contains('rent')||s.contains('cycle')?const Color(0xfff5f3ff):const Color(0xfff1f5f9);
  if(context!=null && Theme.of(context).brightness==Brightness.dark){
    return HSLColor.fromColor(color).withLightness(.21).withSaturation(.42).toColor();
  }
  return color;
}

class DeleteRecordButton extends StatelessWidget {
  const DeleteRecordButton(this.label, this.remove, {super.key});
  final String label;
  final Future<void> Function() remove;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Delete $label',
    icon: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
    onPressed: () async {
      final messenger = ScaffoldMessenger.of(context);
      final confirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _DeletePrompt(label),
      );
      if (confirmed != true || !context.mounted) return;
      try {
        await remove();
        if (messenger.mounted) {
          messenger.showSnackBar(SnackBar(content: ShopText('$label deleted'),
            duration: const Duration(seconds: 2)));
        }
      } catch (error) {
        if (messenger.mounted) {
          messenger.showSnackBar(SnackBar(content: ShopText('Delete failed: $error')));
        }
      }
    },
  );
}

class _DeletePrompt extends StatefulWidget {
  const _DeletePrompt(this.label);
  final String label;
  @override
  State<_DeletePrompt> createState() => _DeletePromptState();
}

class _DeletePromptState extends State<_DeletePrompt> {
  Timer? timer;
  int seconds = 5;

  void finish(bool confirmed) {
    timer?.cancel();
    if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context, confirmed);
    }
  }

  void start() {
    if (timer != null) return;
    setState(() {
      timer = Timer.periodic(const Duration(seconds: 1), (tick) {
        if (!mounted) return;
        if (tick.tick >= 5) {
          finish(true);
        } else {
          setState(() => seconds = 5 - tick.tick);
        }
      });
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: ShopText('Delete ${widget.label}?'),
    content: timer == null
        ? const ShopText('This removes this record and its entries. You have five seconds to undo.')
        : Column(mainAxisSize: MainAxisSize.min, children: [
            ShopText('Deleting in $seconds seconds'),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: seconds / 5),
          ]),
    actions: [
      TextButton(onPressed: () => finish(false),
        child: ShopText(timer == null ? 'Cancel' : 'Undo')),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error,
          foregroundColor: Theme.of(context).colorScheme.onError),
        onPressed: timer == null ? start : () => finish(true),
        child: ShopText(timer == null ? 'Delete' : 'Delete now'),
      ),
    ],
  );
}

class LoadingCards extends StatelessWidget {
  const LoadingCards({super.key});
  @override Widget build(BuildContext context)=>ListView(
    padding:const EdgeInsets.all(16),children:[for(final h in [100.0,72.0,72.0])
      Container(height:h,margin:const EdgeInsets.only(bottom:12),
        decoration:BoxDecoration(color:AppPalette.of(context).subtle,borderRadius:BorderRadius.circular(16)))]);
}
