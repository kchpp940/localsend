import 'package:flutter/material.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/provider/history/history_resend_provider.dart';
import 'package:localsend_app/util/file_type_ext.dart';
import 'package:routerino/routerino.dart';

class HistoryResendResultDialog extends StatelessWidget {
  final ResendResult result;

  const HistoryResendResultDialog({
    super.key,
    required this.result,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(
            result.allSuccess ? Icons.check_circle : Icons.info_outline,
            color: result.allSuccess
                ? Colors.green
                : result.hasErrors
                    ? Colors.red
                    : Colors.orange,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(t.receiveHistoryPage.resendResult.title)),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildSummary(context),
            const SizedBox(height: 16),
            if (result.successFiles.isNotEmpty)
              _buildFileListSection(
                context: context,
                title: t.receiveHistoryPage.resendResult.successTitle,
                files: result.successFiles,
                color: Colors.green,
                icon: Icons.check_circle,
              ),
            if (result.messageFiles.isNotEmpty)
              _buildFileListSection(
                context: context,
                title: t.receiveHistoryPage.resendResult.messageTitle,
                files: result.messageFiles,
                color: Colors.blue,
                icon: Icons.message,
              ),
            if (result.duplicateFiles.isNotEmpty)
              _buildFileListSection(
                context: context,
                title: t.receiveHistoryPage.resendResult.duplicateTitle,
                files: result.duplicateFiles,
                color: Colors.orange,
                icon: Icons.content_copy,
              ),
            if (result.invalidFiles.isNotEmpty)
              _buildFileListSection(
                context: context,
                title: t.receiveHistoryPage.resendResult.invalidTitle,
                files: result.invalidFiles,
                color: Colors.red,
                icon: Icons.error_outline,
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => context.pop(),
          child: Text(t.general.close),
        ),
        if (result.successFiles.isNotEmpty || result.messageFiles.isNotEmpty)
          FilledButton(
            onPressed: () => context.pop(),
            child: Text(t.receiveHistoryPage.resendResult.goToSend),
          ),
      ],
    );
  }

  Widget _buildSummary(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: result.allSuccess
            ? Colors.green.withOpacity(0.1)
            : result.hasErrors
                ? Colors.red.withOpacity(0.1)
                : Colors.orange.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildSummaryItem(
            icon: Icons.check_circle,
            color: Colors.green,
            count: result.successFiles.length + result.messageFiles.length,
            label: t.receiveHistoryPage.resendResult.added,
          ),
          if (result.duplicateFiles.isNotEmpty)
            _buildSummaryItem(
              icon: Icons.content_copy,
              color: Colors.orange,
              count: result.duplicateFiles.length,
              label: t.receiveHistoryPage.resendResult.duplicates,
            ),
          if (result.invalidFiles.isNotEmpty)
            _buildSummaryItem(
              icon: Icons.error_outline,
              color: Colors.red,
              count: result.invalidFiles.length,
              label: t.receiveHistoryPage.resendResult.invalid,
            ),
        ],
      ),
    );
  }

  Widget _buildSummaryItem({
    required IconData icon,
    required Color color,
    required int count,
    required String label,
  }) {
    return Column(
      children: [
        Icon(icon, color: color),
        const SizedBox(height: 4),
        Text(
          '$count',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildFileListSection({
    required BuildContext context,
    required String title,
    required List<ResendFileItem> files,
    required Color color,
    required IconData icon,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${files.length}',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...files.map((file) => _buildFileListItem(file, color)),
        ],
      ),
    );
  }

  Widget _buildFileListItem(ResendFileItem file, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: [
          Icon(
            file.fileType.getIcon(),
            size: 16,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              file.fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
