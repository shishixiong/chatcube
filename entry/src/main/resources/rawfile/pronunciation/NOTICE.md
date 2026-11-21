# Pronunciation dictionary data

`cmudict.txt` is a subset of the CMU Pronouncing Dictionary, intersected with
the 10,000 most common English words and this app's bundled vocabulary
(local vocab bank + room/city/farm/airport 3D scenes), plus their common
inflected forms. Phonemes are ARPAbet without stress markers.

Generated 2026-11-21. Format: `word<TAB>PH1 PH2 ...`.

## Sources

- CMU Pronouncing Dictionary (public domain, Carnegie Mellon University)
  https://github.com/cmusphinx/cmudict
- google-10000-english (CC BY 3.0, derived from the Google Web Trillion Word
  Corpus by Peter Norvig)
  https://github.com/first20hours/google-10000-english
- npm wrapper `cmu-pronouncing-dictionary` 3.0.0 (ISC)
- npm wrapper `most-common-words-by-language` 3.0.14 (MIT)

Seven project-specific words missing from CMUdict were given manual
pronunciations: airstairs, clothespin, paperclip, papi, pushback,
streetlight, windsock.

On 2026-11-21 a supplementary block was appended for cozy_farm_english
targets that exist in CMUdict but were dropped by the generated 10k /
5-char subset: beehive, compost, firewood, lantern, mushroom, potting,
scarecrow, seedling, signpost, trough, turnip, windpump.
