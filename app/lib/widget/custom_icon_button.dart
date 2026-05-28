import 'package:flutter/material.dart';
import 'package:localsend_app/model/capability_report.dart';
import 'package:localsend_app/provider/capability_report_provider.dart';
import 'package:refena_flutter/refena_flutter.dart';

class CustomIconButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget child;

  const CustomIconButton({
    required this.onPressed,
    required this.child,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final isDesktop = context.ref.watch(capabilityReportProvider).isDesktop;
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: Size.zero,
        shape: const CircleBorder(),
        padding: isDesktop ? const EdgeInsets.symmetric(horizontal: 8, vertical: 16) : const EdgeInsets.all(8),
      ),
      onPressed: onPressed,
      child: child,
    );
  }
}
