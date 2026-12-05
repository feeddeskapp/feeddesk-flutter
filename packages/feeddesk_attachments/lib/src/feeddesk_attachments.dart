import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

import 'image_format.dart';

class FeedDeskAttachments implements FeedDeskMediaPicker {
  FeedDeskAttachments({
    ImagePicker? imagePicker,
    Future<XFile?> Function(List<XTypeGroup> groups)? fileOpener,
    this.maxDimension = 2560,
    this.imageQuality = 85,
  }) : _imagePicker = imagePicker ?? ImagePicker(),
       _openFile =
           fileOpener ?? ((groups) => openFile(acceptedTypeGroups: groups));

  static const pdfTypeGroup = XTypeGroup(
    label: 'PDF',
    extensions: ['pdf'],
    mimeTypes: ['application/pdf'],
    uniformTypeIdentifiers: ['com.adobe.pdf'],
  );

  static const _extensions = {
    'image/png': 'png',
    'image/jpeg': 'jpg',
    'image/webp': 'webp',
  };

  final ImagePicker _imagePicker;
  final Future<XFile?> Function(List<XTypeGroup> groups) _openFile;
  final double maxDimension;
  final int imageQuality;

  @override
  Future<List<FeedDeskAttachment>> pickImages(
    BuildContext context, {
    required int limit,
  }) async {
    if (limit < 1) return const [];
    final files = limit == 1
        ? [
            ?await _imagePicker.pickImage(
              source: ImageSource.gallery,
              maxWidth: maxDimension,
              maxHeight: maxDimension,
              imageQuality: imageQuality,
              requestFullMetadata: false,
            ),
          ]
        : await _imagePicker.pickMultiImage(
            maxWidth: maxDimension,
            maxHeight: maxDimension,
            imageQuality: imageQuality,
            limit: limit,
            requestFullMetadata: false,
          );
    final attachments = <FeedDeskAttachment>[];
    for (final (index, file) in files.take(limit).indexed) {
      final bytes = await file.readAsBytes();
      final mimeType = sniffImageMimeType(bytes) ?? 'application/octet-stream';
      attachments.add(
        FeedDeskAttachment(
          bytes: bytes,
          mimeType: mimeType,
          fileName: 'photo-${index + 1}.${_extensions[mimeType] ?? 'bin'}',
          kind: 'image',
        ),
      );
    }
    return attachments;
  }

  @override
  Future<FeedDeskAttachment?> pickPdf(BuildContext context) async {
    final file = await _openFile(const [pdfTypeGroup]);
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (!isPdf(bytes)) {
      return FeedDeskAttachment(
        bytes: bytes,
        mimeType: 'application/octet-stream',
        fileName: file.name,
        kind: 'file',
      );
    }
    return FeedDeskAttachment.pdf(
      bytes,
      fileName: file.name.isEmpty ? 'document.pdf' : file.name,
    );
  }
}
