import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/model_provider.dart';

class ServerSettingsSheet extends StatefulWidget {
  const ServerSettingsSheet({super.key});

  @override
  State<ServerSettingsSheet> createState() => _ServerSettingsSheetState();
}

class _ServerSettingsSheetState extends State<ServerSettingsSheet> {
  late final TextEditingController _controller;
  late final TextEditingController _apiKeyController;
  bool _showApiKey = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: context.read<ModelProvider>().serverUrl);
    _apiKeyController = TextEditingController(text: context.read<ModelProvider>().apiKey);
  }

  @override
  void dispose() {
    _controller.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final modelProvider = context.read<ModelProvider>();
    final url = _controller.text.trim();

    try {
      await modelProvider.updateServerUrl(url);
      await modelProvider.updateApiKey(_apiKeyController.text);
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Server URL updated'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update server URL: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.dns, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Text('Inference Server', style: Theme.of(context).textTheme.titleLarge),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'LAN上のPCで起動しているserver/app/server.pyの場合は http://192.168.1.2:8000 のように、'
            'Cloud Runにデプロイした場合は https://<service>-<hash>-<region>.a.run.app のように指定してください。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Server URL',
              hintText: 'https://xxxx-xxxx.a.run.app',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _apiKeyController,
            obscureText: !_showApiKey,
            decoration: const InputDecoration(
              labelText: 'API Key (optional)',
              helperText: 'サーバー側でAPI_TOKENを設定している場合のみ入力してください',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _save(),
          ),
          Row(
            children: [
              Checkbox(
                value: _showApiKey,
                onChanged: (checked) => setState(() => _showApiKey = checked ?? false),
              ),
              const Text('API Keyを表示する'),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _save,
                child: const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
