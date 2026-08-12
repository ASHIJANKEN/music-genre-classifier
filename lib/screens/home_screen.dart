import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import '../providers/model_provider.dart';
import '../widgets/classification_results.dart';
import '../widgets/connection_status_indicator.dart';
import '../widgets/server_settings_sheet.dart';

const _recordingDuration = Duration(seconds: 10);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _selectedAudioPath;
  String? _selectedFileName;
  Uint8List? _selectedFileBytes;

  final _recorder = AudioRecorder();
  bool _isRecording = false;
  int _recordingSecondsRemaining = _recordingDuration.inSeconds;
  Timer? _recordingCountdownTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeModel();
    });
  }

  @override
  void dispose() {
    _recordingCountdownTimer?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _initializeModel() async {
    try {
      if (!mounted) return;
      await context.read<ModelProvider>().initializeModel();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to initialize model: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _startRecording() async {
    try {
      final hasPermission = await _recorder.hasPermission();
      if (!hasPermission) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Microphone permission is required to record audio.'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      final tempDir = await getTemporaryDirectory();
      final fileName = 'recording_${DateTime.now().millisecondsSinceEpoch}.m4a';
      final path = '${tempDir.path}/$fileName';

      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);

      if (!mounted) return;
      context.read<ModelProvider>().clearLastClassification();
      setState(() {
        _isRecording = true;
        _recordingSecondsRemaining = _recordingDuration.inSeconds;
      });

      _recordingCountdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        setState(() {
          _recordingSecondsRemaining--;
        });
        if (_recordingSecondsRemaining <= 0) {
          timer.cancel();
          _stopRecordingAndClassify();
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to start recording: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _stopRecordingAndClassify() async {
    _recordingCountdownTimer?.cancel();
    final path = await _recorder.stop();

    if (!mounted) return;
    setState(() {
      _isRecording = false;
    });

    if (path == null) return;

    setState(() {
      _selectedAudioPath = path;
      _selectedFileName = path.split(RegExp(r'[\\/]')).last;
      _selectedFileBytes = null;
    });

    await _classifyAudio();
  }

  Future<void> _pickAudioFile() async {
    try {
      FilePickerResult? result = await FilePicker.pickFiles(
        type: FileType.audio,
        allowMultiple: false,
        withData: kIsWeb, // Load bytes on web
      );

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.single;
        
        setState(() {
          if (kIsWeb) {
            // On web, use bytes and filename
            _selectedFileBytes = file.bytes;
            _selectedFileName = file.name;
            _selectedAudioPath = file.name; // Use filename as identifier
          } else {
            // On mobile/desktop, use file path
            _selectedAudioPath = file.path;
            _selectedFileName = file.name;
            _selectedFileBytes = null;
          }
        });
        
        context.read<ModelProvider>().clearLastClassification();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to pick audio file: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _classifyAudio() async {
    if (_selectedAudioPath == null) return;

    try {
      final modelProvider = context.read<ModelProvider>();
      
      if (kIsWeb && _selectedFileBytes != null) {
        // On web, pass filename and bytes
        await modelProvider.classifyAudioFromBytes(_selectedFileName!, _selectedFileBytes!);
      } else {
        // On mobile/desktop, use file path
        await modelProvider.classifyAudio(_selectedAudioPath!);
      }
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Classification completed!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Classification failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Music Genre Classifier'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              _showServerSettings();
            },
          ),
        ],
      ),
      body: Consumer<ModelProvider>(
        builder: (context, modelProvider, child) {
          if (!modelProvider.isInitialized) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Initializing model...'),
                ],
              ),
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Inference Server',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            InkWell(
                              onTap: modelProvider.connectionStatus == ConnectionStatus.checking
                                  ? null
                                  : () => modelProvider.checkConnection(),
                              borderRadius: BorderRadius.circular(4),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                child: ConnectionStatusIndicator(),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          modelProvider.serverUrl,
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                if (!kIsWeb) ...[
                  ElevatedButton.icon(
                    onPressed: modelProvider.isClassifying
                        ? null
                        : (_isRecording ? _stopRecordingAndClassify : _startRecording),
                    icon: _isRecording
                        ? const Icon(Icons.fiber_manual_record, color: Colors.red)
                        : const Icon(Icons.mic),
                    label: Text(
                      _isRecording
                          ? 'Listening... ${_recordingSecondsRemaining}s (tap to stop)'
                          : 'Record & Classify Genre',
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.all(16),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                ElevatedButton.icon(
                  onPressed: _pickAudioFile,
                  icon: const Icon(Icons.audio_file),
                  label: const Text('Select Audio File'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.all(16),
                  ),
                ),

                if (_selectedAudioPath != null) ...[
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.audio_file, color: Colors.blue),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Selected: ${_selectedFileName ?? _selectedAudioPath!}',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          if (kIsWeb) ...[
                            const SizedBox(height: 8),
                            Text(
                              'File size: ${_selectedFileBytes?.length ?? 0} bytes',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  
                  ElevatedButton.icon(
                    onPressed: modelProvider.isClassifying ? null : _classifyAudio,
                    icon: modelProvider.isClassifying
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.analytics),
                    label: Text(
                      modelProvider.isClassifying
                          ? 'Analyzing...'
                          : 'Classify Genre',
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.all(16),
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    ),
                  ),
                ],
                
                if (modelProvider.error != null) ...[
                  const SizedBox(height: 16),
                  Card(
                    color: Colors.red.shade50,
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.error, color: Colors.red.shade700),
                              const SizedBox(width: 8),
                              Text(
                                'Error',
                                style: TextStyle(
                                  color: Colors.red.shade700,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            modelProvider.error!,
                            style: TextStyle(color: Colors.red.shade700),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            onPressed: () {
                              modelProvider.clearError();
                            },
                            child: const Text('Dismiss'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                
                if (modelProvider.lastClassification != null) ...[
                  const SizedBox(height: 16),
                  ClassificationResults(
                    classification: modelProvider.lastClassification!,
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  void _showServerSettings() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => const ServerSettingsSheet(),
    );
  }
}
