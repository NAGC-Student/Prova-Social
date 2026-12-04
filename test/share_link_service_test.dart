import 'package:flutter_test/flutter_test.dart';
import 'package:prova_social/core/navigation/share_link_service.dart';

void main() {
  const examId = '6a9212b2-9d58-83ea-aaf0-31857216bc8c';
  const questionStableId = 'questa-eh-uma-questao-de-exemplo';

  test('builds and parses exam and question URLs with stable_id', () {
    final examUrl = ShareLinkService.exam(examId);
    final questionUrl = ShareLinkService.question(examId, questionStableId);

    expect(examUrl.toString(), 'https://prova-social.pages.dev/provas/$examId');
    expect(ShareLinkService.parse(examUrl.path)?.examId, examId);
    final question = ShareLinkService.parse(questionUrl.path)!;
    expect(question.examId, examId);
    expect(question.questionStableId, questionStableId);
  });

  test('rejects unknown routes and malformed identifiers', () {
    expect(ShareLinkService.parse('/outro/$examId'), isNull);
    expect(ShareLinkService.parse('/provas/../../secrets'), isNull);
    expect(
      ShareLinkService.parse('/provas/$examId/questao/invalid_id!'),
      isNull,
    );
    expect(
      ShareLinkService.parse('/provas/not-a-uuid/questao/$questionStableId'),
      isNull,
    );
  });

  test('parses legacy UUID question URLs as null (migration path)', () {
    // URLs antigas com UUID devem retornar null para não quebrar links existentes
    // que serão redirecionados no frontend
    const legacyQuestionUrl =
        '/provas/$examId/questao/1a9212b2-9d58-83ea-aaf0-31857216bc8c';
    expect(ShareLinkService.parse(legacyQuestionUrl), isNull);
  });
}
