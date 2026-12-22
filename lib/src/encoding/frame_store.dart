// Where captured frames wait to be encoded. On native platforms they are
// moved to a background isolate without copying; on the web, which has no
// isolates, they are encoded on the main thread.
export 'frame_store_web.dart' if (dart.library.isolate) 'frame_store_io.dart';
