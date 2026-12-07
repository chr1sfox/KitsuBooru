import 'package:drift/drift.dart';

import 'bookmark_folders_table.dart';
import 'bookmarks_table.dart';

/// Many-to-many membership between [BookmarkFolders] and [Bookmarks].
@TableIndex(
  name: 'idx_bookmark_folder_items_bookmark_id',
  columns: {#bookmarkId},
)
class BookmarkFolderItems extends Table {
  IntColumn get folderId =>
      integer().references(BookmarkFolders, #id, onDelete: KeyAction.cascade)();

  IntColumn get bookmarkId =>
      integer().references(Bookmarks, #id, onDelete: KeyAction.cascade)();

  DateTimeColumn get addedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {folderId, bookmarkId};
}
