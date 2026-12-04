abstract interface class TextTranslator {
  Future<bool> areModelsDownloaded();

  Future<void> prepareModels();

  Future<String> translateToEnglish(String vietnameseText);

  Future<void> close();
}
