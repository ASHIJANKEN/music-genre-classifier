import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/model_provider.dart';

class ModelSelector extends StatelessWidget {
  const ModelSelector({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<ModelProvider>(
      builder: (context, modelProvider, child) {
        return Container(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.model_training,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Select Classification Model',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              
              ...modelProvider.availableModels.map((modelType) {
                final isSelected = modelType == modelProvider.selectedModelType;
                final displayName = modelProvider.getModelDisplayName(modelType);
                
                return Card(
                  color: isSelected 
                      ? Theme.of(context).colorScheme.primaryContainer
                      : null,
                  child: ListTile(
                    leading: Radio<String>(
                      value: modelType,
                      groupValue: modelProvider.selectedModelType,
                      onChanged: (value) {
                        if (value != null) {
                          _switchModel(context, modelProvider, value);
                        }
                      },
                    ),
                    title: Text(
                      displayName,
                      style: TextStyle(
                        fontWeight: isSelected ? FontWeight.bold : null,
                        color: isSelected 
                            ? Theme.of(context).colorScheme.onPrimaryContainer
                            : null,
                      ),
                    ),
                    subtitle: Text(
                      _getModelDescription(modelType),
                      style: TextStyle(
                        color: isSelected 
                            ? Theme.of(context).colorScheme.onPrimaryContainer
                            : null,
                      ),
                    ),
                    trailing: isSelected 
                        ? Icon(
                            Icons.check_circle,
                            color: Theme.of(context).colorScheme.onPrimaryContainer,
                          )
                        : null,
                    onTap: () {
                      _switchModel(context, modelProvider, modelType);
                    },
                  ),
                );
              }),
              
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                    },
                    child: const Text('Close'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  String _getModelDescription(String modelType) {
    switch (modelType) {
      case 'tensorflow_lite':
        return 'Local inference, works offline, fast processing';
      case 'cloud_api':
        return 'Cloud-based inference, requires internet, high accuracy';
      default:
        return 'Unknown model type';
    }
  }

  Future<void> _switchModel(
    BuildContext context,
    ModelProvider modelProvider,
    String modelType,
  ) async {
    if (modelType == modelProvider.selectedModelType) {
      Navigator.of(context).pop();
      return;
    }

    try {
      Navigator.of(context).pop();
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Switching model...'),
          duration: Duration(seconds: 2),
        ),
      );

      await modelProvider.switchModel(modelType);
      
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Switched to ${modelProvider.getModelDisplayName(modelType)}',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to switch model: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
