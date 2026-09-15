library;

export 'impl/kind.dart';

import 'db_manager.dart';
import 'impl/kind.dart';

extension DbManagerFactory on DbManagerKind {
  DbManager create() => createDbManager(this);
}
