import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';

import '../editor/domain/project.dart';

class SavedProject {
  const SavedProject({
    required this.id,
    required this.name,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final DateTime? updatedAt;
}

class ProjectStore {
  ProjectStore({
    FirebaseFirestore? firestore,
    FirebaseStorage? storage,
    FirebaseAuth? auth,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _storage = storage ?? FirebaseStorage.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;
  final FirebaseAuth _auth;

  String get _uid {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Sign in before saving a project.');
    return user.uid;
  }

  CollectionReference<Map<String, dynamic>> get _projects =>
      _firestore.collection('projects');

  Stream<List<SavedProject>> watchMine() {
    return _projects.where('ownerId', isEqualTo: _uid).snapshots().map((snap) {
      final items = [
        for (final doc in snap.docs)
          SavedProject(
            id: doc.id,
            name: doc.data()['name'] as String? ?? 'Untitled',
            updatedAt: (doc.data()['updatedAt'] as Timestamp?)?.toDate(),
          ),
      ];
      items.sort((a, b) {
        final left = a.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final right = b.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return right.compareTo(left);
      });
      return items;
    });
  }

  Future<void> ensureUserDoc() async {
    final user = _auth.currentUser;
    if (user == null) return;
    final ref = _firestore.collection('users').doc(user.uid);
    final existing = await ref.get();
    await ref.set({
      'email': user.email,
      'updatedAt': FieldValue.serverTimestamp(),
      if (!existing.exists) 'admin': false,
    }, SetOptions(merge: true));
  }

  Future<String> create(String name) async {
    final doc = _projects.doc();
    await doc.set({
      'ownerId': _uid,
      'name': name,
      'project': {
        'version': 1,
        'ratio': '9:16',
        'resolution': '720p',
        'video': <dynamic>[],
        'text': <dynamic>[],
        'voice': <dynamic>[],
        'music': <dynamic>[],
      },
      'files': <dynamic>[],
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  Future<void> rename(String id, String name) {
    return _projects.doc(id).update({
      'name': name,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteProject(String id) async {
    final doc = await _projects.doc(id).get();
    if (!doc.exists) return;
    if (doc.data()?['ownerId'] != _uid) {
      throw StateError('You can only delete your own projects.');
    }
    final files = (doc.data()?['files'] as List?) ?? const [];
    for (final item in files) {
      final path = (item as Map)['storagePath'] as String?;
      if (path == null) continue;
      try {
        await _storage.ref(path).delete();
      } catch (_) {}
    }
    await _projects.doc(id).delete();
  }

  Future<void> save(
    String id,
    String name,
    Project project, {
    void Function(double progress)? onProgress,
  }) async {
    final uploaded = <Map<String, dynamic>>[];
    final files = project.collectFiles();
    for (var i = 0; i < files.length; i++) {
      final file = files[i];
      final bytes = await file.readAsBytes();
      final safeName = _safeName(file.name, i);
      final storagePath = 'users/$_uid/projects/$id/$safeName';
      final contentType = _contentType(safeName);
      final task = _storage.ref(storagePath).putData(
            bytes,
            SettableMetadata(contentType: contentType),
          );
      if (onProgress != null) {
        task.snapshotEvents.listen((snapshot) {
          final total = snapshot.totalBytes == 0 ? 1 : snapshot.totalBytes;
          final fileProgress = snapshot.bytesTransferred / total;
          onProgress((i + fileProgress) / files.length);
        });
      }
      await task;
      uploaded.add({
        'name': safeName,
        'storagePath': storagePath,
        'size': bytes.length,
        'contentType': contentType,
      });
    }
    await _projects.doc(id).set({
      'ownerId': _uid,
      'name': name,
      'project': project.toJson(),
      'files': uploaded,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    onProgress?.call(1);
  }

  Future<({Project project, String name})> load(String id) async {
    final doc = await _projects.doc(id).get();
    final data = doc.data();
    if (data == null) throw StateError('Project not found.');
    if (data['ownerId'] != _uid) {
      throw StateError('You can only open your own projects.');
    }
    final stored = (data['files'] as List?) ?? const [];
    final files = <XFile>[];
    for (final item in stored) {
      final map = Map<String, dynamic>.from(item as Map);
      final path = map['storagePath'] as String;
      final bytes = await _storage.ref(path).getData();
      if (bytes == null) continue;
      files.add(
        XFile.fromData(
          bytes,
          name: map['name'] as String? ?? 'file',
          mimeType: map['contentType'] as String?,
          path: path,
        ),
      );
    }
    final json = Map<String, dynamic>.from(data['project'] as Map);
    return (
      project: Project.fromJson(json, files: files),
      name: data['name'] as String? ?? 'Untitled',
    );
  }

  Future<void> deleteAllMine() async {
    final snap = await _projects.where('ownerId', isEqualTo: _uid).get();
    for (final doc in snap.docs) {
      await deleteProject(doc.id);
    }
    try {
      await _firestore.collection('users').doc(_uid).delete();
    } catch (_) {}
  }

  String _safeName(String name, int index) {
    final cleaned = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (cleaned.isEmpty) return 'file-$index';
    return cleaned;
  }

  String _contentType(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.mp4') || lower.endsWith('.mov')) return 'video/mp4';
    if (lower.endsWith('.webm')) return 'video/webm';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.m4a') || lower.endsWith('.aac')) return 'audio/mp4';
    return 'application/octet-stream';
  }
}
