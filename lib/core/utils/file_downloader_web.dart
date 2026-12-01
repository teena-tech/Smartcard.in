import 'dart:js_interop';
import 'dart:typed_data';

@JS('Blob')
extension type _JSBlob._(JSObject _) implements JSObject {
  external factory _JSBlob(JSArray<JSAny?> blobParts);
}

@JS('URL.createObjectURL')
external String _createObjectUrl(_JSBlob blob);

@JS('URL.revokeObjectURL')
external void _revokeObjectUrl(String url);

@JS('document.createElement')
external _JSAnchorElement _createAnchor(String tagName);

extension type _JSAnchorElement._(JSObject _) implements JSObject {
  external set href(String value);
  external void setAttribute(String name, String value);
  external void click();
}

Future<String?> saveFileToDevice(String fileName, Uint8List bytes) async {
  final blob = _JSBlob([bytes.toJS].toJS);
  final url = _createObjectUrl(blob);
  _createAnchor('a')
    ..href = url
    ..setAttribute('download', fileName)
    ..click();
  _revokeObjectUrl(url);
  return null;
}
