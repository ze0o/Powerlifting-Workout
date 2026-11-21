// Set videos on the phone: record or pick a clip, keep it in the app's own folder,
// and clean up files no set points to any more. Uploading for a coach is in cloud.dart.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'store.dart';

/// Videos need a real file system (Android or iOS), not the web build.
bool get videosSupported => !kIsWeb;

/// Longest clip the camera records. A single lift takes well under a minute.
const kMaxClip = Duration(seconds: 60);

/// Largest clip that can be shared with a coach (the storage bucket's limit).
const kMaxUploadBytes = 50 * 1024 * 1024;

Future<Directory> _videoDir() async {
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory('${docs.path}${Platform.pathSeparator}set_videos');
  if (!await dir.exists()) await dir.create(recursive: true);
  return dir;
}

/// Records with the camera or picks from the gallery, then copies the clip into
/// the app's folder (the original stays where it was). Null when cancelled.
Future<SetVideo?> captureSetVideo({required bool camera}) async {
  if (!videosSupported) return null;
  final picked = await ImagePicker().pickVideo(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    maxDuration: kMaxClip,
    preferredCameraDevice: CameraDevice.rear,
  );
  if (picked == null) return null;
  final id = uid('v');
  final dot = picked.path.lastIndexOf('.');
  final ext = dot > 0 && picked.path.length - dot <= 5 ? picked.path.substring(dot).toLowerCase() : '.mp4';
  final dir = await _videoDir();
  final dest = '${dir.path}${Platform.pathSeparator}$id$ext';
  await picked.saveTo(dest);
  return SetVideo(id: id, local: dest);
}

/// True when the clip's file is on this phone.
Future<bool> hasLocalFile(SetVideo v) async {
  if (!videosSupported || v.local.isEmpty) return false;
  return File(v.local).exists();
}

Future<int> localFileSize(SetVideo v) async => (await hasLocalFile(v)) ? File(v.local).length() : 0;

Future<Uint8List> readLocalFile(SetVideo v) => File(v.local).readAsBytes();

Future<void> deleteLocalFile(SetVideo v) async {
  try {
    if (await hasLocalFile(v)) await File(v.local).delete();
  } catch (_) {}
}

/// Deletes clips in the app's folder that no set points to (after a set,
/// exercise, workout or program was removed). Returns how many were deleted.
Future<int> cleanOrphanVideos(AppStore store) async {
  if (!videosSupported || !store.loaded || store.programs.isEmpty) return 0;
  try {
    final keep = store.videoFiles;
    final dir = await _videoDir();
    var n = 0;
    await for (final f in dir.list()) {
      if (f is File && !keep.contains(f.path)) {
        await f.delete();
        n++;
      }
    }
    return n;
  } catch (_) {
    return 0;
  }
}

/// Content type for an upload, from the file name.
String videoContentType(String path) {
  final p = path.toLowerCase();
  if (p.endsWith('.mov')) return 'video/quicktime';
  if (p.endsWith('.3gp')) return 'video/3gpp';
  if (p.endsWith('.webm')) return 'video/webm';
  return 'video/mp4';
}
