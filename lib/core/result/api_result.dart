import '../error/failure.dart';

sealed class ApiResult<T> {
  const ApiResult();

  R fold<R>(
    R Function(Failure failure) onError,
    R Function(T data) onSuccess,
  ) {
    return switch (this) {
      Error<T>(:final failure) => onError(failure),
      Success<T>(:final data) => onSuccess(data),
    };
  }
}

final class Success<T> extends ApiResult<T> {
  const Success(this.data);
  final T data;
}

final class Error<T> extends ApiResult<T> {
  const Error(this.failure);
  final Failure failure;
}
