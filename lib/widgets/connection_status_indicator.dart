import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/model_provider.dart';

class ConnectionStatusIndicator extends StatelessWidget {
  const ConnectionStatusIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    final status = context.select<ModelProvider, ConnectionStatus>(
      (provider) => provider.connectionStatus,
    );

    final (Color color, IconData icon, String label) = switch (status) {
      ConnectionStatus.connected => (Colors.green, Icons.check_circle, '接続中'),
      ConnectionStatus.disconnected => (Colors.red, Icons.error, '未接続'),
      ConnectionStatus.checking => (Colors.orange, Icons.sync, '確認中...'),
      ConnectionStatus.unknown => (Colors.grey, Icons.help_outline, '不明'),
    };

    return Tooltip(
      message: status == ConnectionStatus.disconnected
          ? 'サーバーに接続できません。server.pyが起動しているか、WSLのネットワーク設定を確認してください。'
          : 'サーバー接続状態: $label',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}
