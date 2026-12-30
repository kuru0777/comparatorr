import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Dosya pencereleri. Testler ve ekran görüntüleri sahtesini kullanır.
abstract class FileAccess {
  Future<String?> open({required String title, required List<String> extensions});

  /// Kaydedilen yolu döner; vazgeçilirse null.
  Future<String?> save({required String title, required String fileName, required List<int> bytes});
}

class SystemFileAccess implements FileAccess {
  const SystemFileAccess();

  @override
  Future<String?> open({required String title, required List<String> extensions}) async {
    final file = await FilePicker.pickFile(
      dialogTitle: title,
      type: extensions.isEmpty ? FileType.any : FileType.custom,
      allowedExtensions: extensions.isEmpty ? null : extensions,
    );
    return file?.path;
  }

  @override
  Future<String?> save({required String title, required String fileName, required List<int> bytes}) async {
    final ext = fileName.split('.').last;
    final uri = await FilePicker.saveFile(
      dialogTitle: title,
      fileName: fileName,
      bytes: Uint8List.fromList(bytes),
      windowsOptions: WindowsOptions(saveExtensions: [ext]),
      linuxOptions: LinuxOptions(saveExtensions: [ext]),
    );
    return uri?.toFilePath();
  }
}
