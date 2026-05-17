enum ExtractionStatus {
  idle,
  success,
  failure,
}

class ExtractionResult {
  const ExtractionResult({
    required this.status,
    required this.fileName,
    required this.message,
    this.generatedXmp,
    this.outputFileName,
    this.sourceType,
    this.details = const <String, String>{},
  });

  final ExtractionStatus status;
  final String fileName;
  final String message;
  final String? generatedXmp;
  final String? outputFileName;
  final String? sourceType;
  final Map<String, String> details;

  bool get isSuccess => status == ExtractionStatus.success && generatedXmp != null;

  static const idle = ExtractionResult(
    status: ExtractionStatus.idle,
    fileName: '',
    message: '选择图片或 JSON 文件开始处理。',
  );
}

class BatchExtractionResult {
  const BatchExtractionResult({
    required this.results,
    required this.summary,
  });

  final List<ExtractionResult> results;
  final String summary;

  int get totalCount => results.length;

  int get successCount => results.where((result) => result.isSuccess).length;

  int get failureCount => results.where((result) => result.status == ExtractionStatus.failure).length;

  List<ExtractionResult> get successfulResults =>
      results.where((result) => result.isSuccess).toList(growable: false);

  static const idle = BatchExtractionResult(
    results: <ExtractionResult>[],
    summary: '选择图片或 JSON 文件开始处理。',
  );
}
