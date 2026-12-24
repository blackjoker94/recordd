sealed class Failure {
  const Failure(this.message);
  final String message;
}

final class PermissionFailure extends Failure {
  const PermissionFailure(super.message);
}

final class RecordingFailure extends Failure {
  const RecordingFailure(super.message);
}

final class OemImportFailure extends Failure {
  const OemImportFailure(super.message);
}

final class StorageFailure extends Failure {
  const StorageFailure(super.message);
}

final class PlatformFailure extends Failure {
  const PlatformFailure(super.message);
}

final class UnexpectedFailure extends Failure {
  const UnexpectedFailure(super.message);
}
