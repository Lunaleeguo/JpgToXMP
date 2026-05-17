import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/extraction_result.dart';
import '../services/export_service.dart';
import '../services/extraction_service.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _extractionService = ExtractionService();
  final _exportService = ExportService();

  BatchExtractionResult _batchResult = BatchExtractionResult.idle;
  bool _isProcessing = false;
  bool _isExporting = false;
  List<File> _lastExportedFiles = const <File>[];
  String? _lastExportDirectory;
  String? _exportMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('XMP Filter Builder'),
        centerTitle: true,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              _HeroCard(isProcessing: _isProcessing, onPickFile: _pickFile),
              const SizedBox(height: 20),
              _BatchResultCard(
                batchResult: _batchResult,
                lastExportedFiles: _lastExportedFiles,
                lastExportDirectory: _lastExportDirectory,
                isExporting: _isExporting,
                onExportAll: _batchResult.successCount > 0 ? _exportXmp : null,
                onOpenDirectory: _lastExportDirectory != null ? _openExportDirectory : null,
                exportMessage: _exportMessage,
              ),
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('处理规则', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 12),
                      const Text(
                        '1. 选择图片或 JSON 文件。\n'
                        '2. 如果检测到 XMP-crs，就生成 .xmp。\n'
                        '3. 如果没有 XMP-crs，就直接输出失败原因。\n'
                        '4. 图片优先直接提取内嵌 XMP；JSON 则根据 XMP 分组重建。',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickFile() async {
    setState(() {
      _isProcessing = true;
      _lastExportedFiles = const <File>[];
      _lastExportDirectory = null;
      _exportMessage = null;
    });

    try {
      final picked = await FilePicker.platform.pickFiles(
        withData: true,
        allowMultiple: true,
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'heic', 'json'],
      );

      if (picked == null || picked.files.isEmpty) {
        setState(() {
          _batchResult = const BatchExtractionResult(
            results: <ExtractionResult>[],
            summary: '未选择文件。',
          );
        });
        return;
      }

      final results = <ExtractionResult>[];
      for (final file in picked.files) {
        results.add(await _extractionService.process(file));
      }

      setState(() {
        _batchResult = BatchExtractionResult(
          results: results,
          summary:
              '共处理 ${results.length} 个文件，成功 ${results.where((item) => item.isSuccess).length} 个，失败 ${results.where((item) => item.status == ExtractionStatus.failure).length} 个。',
        );
      });
    } finally {
      setState(() {
        _isProcessing = false;
      });
    }
  }

  Future<void> _exportXmp() async {
    final successful = _batchResult.successfulResults;
    if (successful.isEmpty) {
      _showMessage('当前没有可导出的 XMP 文件。');
      return;
    }

    setState(() {
      _isExporting = true;
      _exportMessage = null;
    });

    try {
      final exportEntries = successful
          .where((item) => item.outputFileName != null && item.generatedXmp != null)
          .map((item) => MapEntry(item.outputFileName!, item.generatedXmp!))
          .toList(growable: false);

      if (exportEntries.isEmpty) {
        throw const FileSystemException('当前结果没有可写出的 XMP 内容。');
      }

      if (Platform.isAndroid || Platform.isIOS) {
        final savedPaths = await _exportService.saveManyXmpWithSystemDialog(
          files: exportEntries,
        );

        if (!mounted) {
          return;
        }

        setState(() {
          _lastExportedFiles = savedPaths.map(File.new).toList(growable: false);
          _lastExportDirectory = null;
          _exportMessage = '已通过系统保存 ${savedPaths.length} 个 XMP 文件。';
        });

        _showMessage(_exportMessage!);
        return;
      }

      final selectedDirectory = await FilePicker.platform.getDirectoryPath(
        dialogTitle: '选择 XMP 导出文件夹',
      );

      if (selectedDirectory == null || selectedDirectory.isEmpty) {
        _showMessage('未选择导出文件夹。');
        return;
      }

      final files = await _exportService.writeManyXmpToDirectory(
        directory: Directory(selectedDirectory),
        files: exportEntries,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _lastExportedFiles = files;
        _lastExportDirectory = selectedDirectory;
        _exportMessage = '已导出 ${files.length} 个 XMP 文件到: $selectedDirectory';
      });

      _showMessage(_exportMessage!);
    } catch (error) {
      setState(() {
        _exportMessage = '导出失败：$error';
      });
      _showMessage(_exportMessage!);
    } finally {
      if (mounted) {
        setState(() {
          _isExporting = false;
        });
      }
    }
  }

  Future<void> _openExportDirectory() async {
    final directory = _lastExportDirectory;
    if (directory == null || directory.isEmpty) {
      return;
    }

    try {
      await _exportService.openDirectory(directory);
    } catch (_) {}
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.isProcessing,
    required this.onPickFile,
  });

  final bool isProcessing;
  final Future<void> Function() onPickFile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          colors: [Color(0xFF3E2C22), Color(0xFFB66A25)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '提取或重建 XMP 滤镜文件',
              style: theme.textTheme.headlineSmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '上传图片或 JSON。如果文件中带有 XMP-crs，就直接生成 .xmp；没有就输出原因。',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: Colors.white.withValues(alpha: 0.88),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: isProcessing ? null : () => onPickFile(),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF2B1D16),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
              ),
              child: Text(isProcessing ? '处理中...' : '选择图片或 JSON'),
            ),
          ],
        ),
      ),
    );
  }
}

class _BatchResultCard extends StatelessWidget {
  const _BatchResultCard({
    required this.batchResult,
    required this.lastExportedFiles,
    required this.lastExportDirectory,
    required this.isExporting,
    required this.onExportAll,
    required this.onOpenDirectory,
    required this.exportMessage,
  });

  final BatchExtractionResult batchResult;
  final List<File> lastExportedFiles;
  final String? lastExportDirectory;
  final bool isExporting;
  final VoidCallback? onExportAll;
  final VoidCallback? onOpenDirectory;
  final String? exportMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasAnyResult = batchResult.results.isNotEmpty;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  batchResult.successCount > 0 ? Icons.layers_rounded : Icons.info_outline_rounded,
                  color:
                      batchResult.successCount > 0 ? const Color(0xFF2E7D32) : const Color(0xFF8A5A00),
                ),
                const SizedBox(width: 10),
                Text('批量处理结果', style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 16),
            Text(batchResult.summary, style: theme.textTheme.bodyLarge),
            if (hasAnyResult) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  Chip(label: Text('总数: ${batchResult.totalCount}')),
                  Chip(label: Text('成功: ${batchResult.successCount}')),
                  Chip(label: Text('失败: ${batchResult.failureCount}')),
                ],
              ),
            ],
            if (batchResult.successCount > 0) ...[
              const SizedBox(height: 18),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  FilledButton.icon(
                    onPressed: isExporting ? null : onExportAll,
                    icon: const Icon(Icons.folder_open_rounded),
                    label: Text(
                      isExporting
                          ? '导出中...'
                          : (Platform.isAndroid || Platform.isIOS)
                              ? '逐个保存 XMP'
                              : '选择文件夹并导出',
                    ),
                  ),
                  if (lastExportDirectory != null)
                    OutlinedButton.icon(
                      onPressed: onOpenDirectory,
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('打开导出文件夹'),
                    ),
                ],
              ),
            ],
            if (lastExportedFiles.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                lastExportDirectory == null
                    ? '最近生成 ${lastExportedFiles.length} 个临时文件用于分享'
                    : '最近已导出 ${lastExportedFiles.length} 个文件到: $lastExportDirectory',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (exportMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                exportMessage!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: const Color(0xFF2E7D32),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (hasAnyResult) ...[
              const SizedBox(height: 20),
              ...batchResult.results.map((result) => _SingleResultTile(result: result)),
            ],
          ],
        ),
      ),
    );
  }
}

class _SingleResultTile extends StatelessWidget {
  const _SingleResultTile({
    required this.result,
  });

  final ExtractionResult result;

  @override
  Widget build(BuildContext context) {
    final success = result.isSuccess;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: success ? const Color(0xFFB9D8BC) : const Color(0xFFE4D1A5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                success ? Icons.check_circle_rounded : Icons.cancel_rounded,
                size: 18,
                color: success ? const Color(0xFF2E7D32) : const Color(0xFF9A6700),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  result.fileName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (result.sourceType != null)
                Text(
                  result.sourceType!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(result.message),
          if (result.details.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: result.details.entries
                  .map((entry) => Chip(label: Text('${entry.key}: ${entry.value}')))
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}
