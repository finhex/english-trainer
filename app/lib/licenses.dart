import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;

/// What the app holds that is not its own, on the licences page (Settings,
/// About): the guides' typefaces; the dictionaries, word lists and
/// pronunciations with their licences; and what is reproduced for personal
/// study only. Flutter adds the packages' own. The same as the README's
/// "Content sources".
void registerLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final (font, file) in [
      ('Bitter', 'Bitter'),
      ('Golos Text', 'GolosText'),
      ('JetBrains Mono', 'JetBrainsMono'),
      ('Noto Sans Symbols 2, Noto Sans Math', 'Noto'),
    ]) {
      yield LicenseEntryWithLineBreaks(
          [font], await rootBundle.loadString('assets/fonts/OFL-$file.txt'));
    }
    // licences as their sources ship them (app/assets/licenses/)
    for (final (name, source, file) in _shipped) {
      yield LicenseEntryWithLineBreaks([
        name
      ], '$source\n\n${await rootBundle.loadString('assets/licenses/$file.txt')}');
    }
    for (final (name, text) in _credits) {
      yield LicenseEntryWithLineBreaks([name], text);
    }
  });
}

const _shipped = [
  (
    'WordNet 3.0',
    'Word senses and their examples: Princeton WordNet 3.0, read through '
        'NLTK.',
    'wordnet-3.0'
  ),
  (
    'CMU Pronouncing Dictionary',
    'The stress marks of the IPA transcriptions: the CMU Pronouncing '
        'Dictionary, read through NLTK.',
    'cmudict'
  ),
  (
    'FreeDict English-Russian',
    'FreeDict eng-rus, 2025.11.23 (https://freedict.org/): Russian '
        'translations. Creative Commons Attribution-ShareAlike 3.0:',
    'freedict-eng-rus'
  ),
  (
    'FreeDict English-Polish',
    'FreeDict eng-pol, 0.2.1 (https://freedict.org/): Polish translations. '
        'GNU General Public License, version 3:',
    'freedict-eng-pol'
  ),
];

const _credits = [
  (
    'Open English WordNet',
    'Word senses: Open English WordNet, 2025 edition '
        '(https://en-word.net/), under the Creative Commons Attribution 4.0 '
        'International licence (https://creativecommons.org/licenses/by/4.0/).'
  ),
  (
    'Wiktionary',
    'Senses, examples, forms, etymologies and translations from the English '
        'and the Russian Wiktionary (https://www.wiktionary.org/), as '
        'extracted by kaikki.org (https://kaikki.org/): Creative Commons '
        'Attribution-ShareAlike (https://creativecommons.org/licenses/by-sa/4.0/) '
        'and the GNU Free Documentation License.'
  ),
  (
    'WikiPron',
    'British and American IPA transcriptions: WikiPron '
        '(https://github.com/CUNY-CL/wikipron), taken from Wiktionary under '
        'Creative Commons Attribution-ShareAlike.'
  ),
  (
    'Word lists and levels',
    'The words and their CEFR levels: the Maximax67 Words-CEFR-Dataset '
        '(https://github.com/Maximax67/Words-CEFR-Dataset), checked against '
        'EFLLex (Dürlich & François 2018, CENTAL, UCLouvain, '
        'https://cental.uclouvain.be/cefrlex/efllex/; Creative Commons '
        'Attribution-NonCommercial-ShareAlike), the CEFR-J Vocabulary Profile '
        '(Open Language Profiles, '
        'https://github.com/openlanguageprofiles/olp-en-cefrj), the New '
        'General Service List (Browne, Culligan & Phillips; Creative Commons '
        'Attribution-ShareAlike) and the BNC/COCA frequency lists.'
  ),
  (
    'MUSE',
    'Russian translations of some words: the MUSE bilingual dictionaries '
        '(Facebook AI Research, https://github.com/facebookresearch/MUSE), '
        'Creative Commons Attribution-NonCommercial 4.0.'
  ),
  (
    'DeepL',
    'Russian translations of the example sentences and the definitions, and '
        'of some words: made with the DeepL API (https://www.deepl.com/).'
  ),
  (
    '1st English — учим английский',
    'The 32 course lessons and their 11,504 practice sentences are not '
        "original to this app. They were written by the team behind the "
        'Android app «1st English — учим английский» '
        '(com.kirson.firstenglish), developers from Kyrgyzstan, and are '
        'reproduced here for personal study only. All credit for the course '
        'is theirs; none of it is licensed to this project.'
  ),
  (
    'Cambridge dictionaries',
    "The Cambridge Advanced Learner's Dictionary, the Cambridge Academic "
        'Content Dictionary and the Cambridge Business English Dictionary, '
        '© Cambridge University Press & Assessment. Not licensed to this '
        'project: for personal use only.'
  ),
  (
    'diki.pl',
    'The English-Polish dictionary of diki.pl (https://www.diki.pl/). Not '
        'licensed to this project: for personal use only.'
  ),
  (
    'WooordHunt',
    'The English-Russian dictionary of WooordHunt (https://wooordhunt.ru/). '
        'Not licensed to this project: for personal use only.'
  ),
  (
    'Yandex Dictionary',
    'English-Russian entries and their examples from Yandex Dictionary; each '
        'example names its own source. Not licensed to this project: for '
        'personal use only.'
  ),
];
