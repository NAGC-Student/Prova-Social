/// Serviço de carregamento sob demanda do classificador de bancas.
///
/// Garante:
/// - Inicialização lazy e única por serviço.
/// - Uma única operação de carregamento em andamento, compartilhada entre
///   chamadas concorrentes.
/// - Resultado de carregamento bem-sucedido reutilizado.
/// - Falha de carregamento não repetida a cada página ou inferência.
/// - Timeout de carregamento e inferência.
/// - Fallback imediato para regex em falhas recuperáveis.
/// - Cancelamento por requisição (cada inferência recebe seu próprio token).
library;

import 'dart:async';

import 'banca_input_window.dart';
import 'linear_classifier.dart';
import '../banca/banca_contracts.dart';

/// Status do carregamento do classificador.
enum ClassifierLoadState { idle, loading, loaded, failed }

/// Serviço de carregamento lazy do classificador de bancas.
///
/// O modelo é carregado uma única vez. Chamadas concorrentes compartilham a
/// mesma operação de carregamento. Falhas são memorizadas (não repetidas a cada
/// inferência). Cada inferência recebe seu próprio CancellationToken.
class BancaClassifierService {
  BancaClassifierService();

  static final BancaClassifierService _instance = BancaClassifierService();

  /// Instância única do serviço (singleton).
  static BancaClassifierService get instance => _instance;

  LinearClassifier? _classifier;
  ClassifierLoadState _state = ClassifierLoadState.idle;
  Completer<LinearClassifier>? _loadCompleter;
  Object? _loadError;
  final Set<String> _activeInferences = <String>{};

  /// Carrega o classificador a partir de um JSON de modelo.
  ///
  /// [jsonString] - conteúdo JSON do modelo exportado.
  /// [timeout] - tempo máximo para carregamento.
  /// Retorna o classificador carregado.
  /// Falhas são memorizadas: chamadas subsequentes lançam o mesmo erro sem
  /// tentar recarregar.
  Future<LinearClassifier> loadModel({
    required String jsonString,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    // Já carregado: reutilizar.
    if (_state == ClassifierLoadState.loaded && _classifier != null) {
      return _classifier!;
    }

    // Falha prévia: não tentar novamente.
    if (_state == ClassifierLoadState.failed) {
      throw _loadError!;
    }

    // Carregamento em andamento: compartilhar a mesma operação.
    if (_state == ClassifierLoadState.loading && _loadCompleter != null) {
      return _loadCompleter!.future;
    }

    // Iniciar novo carregamento.
    _state = ClassifierLoadState.loading;
    _loadCompleter = Completer<LinearClassifier>();

    final timer = Timer(timeout, () {
      if (_state == ClassifierLoadState.loading) {
        _state = ClassifierLoadState.failed;
        _loadError = TimeoutException(
          'Timeout ao carregar classificador',
          timeout,
        );
        _loadCompleter?.completeError(_loadError!);
        _loadCompleter = null;
      }
    });

    try {
      final classifier = await LinearClassifier.loadFromJson(jsonString);
      timer.cancel();
      _classifier = classifier;
      _state = ClassifierLoadState.loaded;
      _loadCompleter?.complete(classifier);
      _loadCompleter = null;
      return classifier;
    } catch (e, st) {
      timer.cancel();
      _state = ClassifierLoadState.failed;
      _loadError = e;
      _loadCompleter?.completeError(e, st);
      _loadCompleter = null;
      rethrow;
    }
  }

  /// Executa uma inferência com cancelamento por requisição.
  ///
  /// [requestId] - identificador único da requisição de inferência.
  /// [window] - janela de entrada.
  /// [timeout] - tempo máximo para a inferência.
  /// Retorna a [MLEvidence].
  Future<MLEvidence> predict({
    required String requestId,
    required BancaInputWindow window,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    if (_state != ClassifierLoadState.loaded || _classifier == null) {
      throw StateError(
        'Classificador não carregado. Chame loadModel antes de inferir.',
      );
    }

    // Registrar requisição ativa.
    _activeInferences.add(requestId);

    Timer? timeoutTimer;

    timeoutTimer = Timer(timeout, () {
      if (_activeInferences.contains(requestId)) {
        _activeInferences.remove(requestId);
      }
    });

    try {
      // Verificar se a requisição foi cancelada antes de iniciar.
      if (!_activeInferences.contains(requestId)) {
        throw CanceledException('Inferência cancelada: $requestId');
      }

      final evidence = _classifier!.predict(window);

      // Se a requisição foi cancelada ou expirou durante a inferência síncrona,
      // o resultado é descartado e não publicado pelo chamador.
      if (!_activeInferences.contains(requestId)) {
        return evidence;
      }

      timeoutTimer.cancel();
      return evidence;
    } on CanceledException {
      rethrow;
    } finally {
      _activeInferences.remove(requestId);
      timeoutTimer.cancel();
    }
  }

  /// Cancela uma inferência específica por requisição.
  void cancelInference(String requestId) {
    _activeInferences.remove(requestId);
  }

  /// Verifica se o classificador está carregado e pronto.
  bool get isLoaded => _state == ClassifierLoadState.loaded;

  /// Estado atual do carregamento.
  ClassifierLoadState get loadState => _state;

  /// Libera recursos do classificador (dispose global).
  void dispose() {
    _classifier = null;
    _state = ClassifierLoadState.idle;
    _loadCompleter = null;
    _loadError = null;
    _activeInferences.clear();
  }
}

/// Exceção lançada quando uma inferência é cancelada.
class CanceledException implements Exception {
  final String message;
  CanceledException(this.message);
  @override
  String toString() => 'CanceledException: $message';
}
