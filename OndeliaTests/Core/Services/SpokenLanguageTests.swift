import Foundation
import Testing
@testable import Isora

struct SpokenLanguageTests {
    private func sample(
        _ language: String, words: Int = 50, confidence: Double, likelihood: Double = 1
    ) -> SpokenLanguage.Sample {
        .init(locale: Locale(identifier: language), words: words, confidence: confidence, likelihood: likelihood)
    }

    @Test("The language whose recogniser is sure of its words wins, first or last")
    func picksTheSurest() {
        let (french, english) = (sample("fr_FR", confidence: 0.92), sample("en_US", confidence: 0.48))
        #expect(SpokenLanguage.best(of: [english, french])?.locale.identifier == "fr_FR")
        #expect(SpokenLanguage.best(of: [french, english])?.locale.identifier == "fr_FR")
    }

    @Test("Text that does not read like its language counts against it")
    func readingBreaksATie() {
        let nonsense = sample("en_US", confidence: 0.7, likelihood: 0.1)
        let real = sample("fr_FR", confidence: 0.68, likelihood: 0.98)
        #expect(SpokenLanguage.best(of: [nonsense, real])?.locale.identifier == "fr_FR")
    }

    @Test("Guesses alone name no language, and music is not narration")
    func nothingPlausible() {
        let guesses = [sample("en_US", confidence: 0.4), sample("fr_FR", confidence: 0.35)]
        #expect(SpokenLanguage.best(of: guesses) == nil)
        #expect(SpokenLanguage.heardNarration(in: guesses))

        let music = [sample("en_US", words: 3, confidence: 0.9)]
        #expect(SpokenLanguage.best(of: music) == nil)
        #expect(!SpokenLanguage.heardNarration(in: music))
    }

    @Test("It listens inside the audiobook, not to its first announcement")
    func samplePositions() {
        #expect(SpokenLanguage.samplePositions(in: 1000) == [400, 700])
        #expect(SpokenLanguage.samplePositions(in: 30) == [0])
        #expect(SpokenLanguage.samplePositions(in: 0) == [0])
    }

    @Test("One locale per language is tried, the first one named")
    func distinctLanguages() {
        let locales = ["fr_CA", "en_GB", "fr_FR", "en_US", "de_DE"].map(Locale.init(identifier:))
        #expect(SpokenLanguage.distinct(locales).map(\.identifier) == ["fr_CA", "en_GB", "de_DE"])
    }

    @Test("Titles hint at a language only when they say enough")
    func languageOfTitles() {
        let french = ["Le Comte de Monte-Cristo", "Le père et le fils", "Les fiançailles"]
        #expect(SpokenLanguage.language(ofTitles: french)?.language.languageCode?.identifier == "fr")
        #expect(SpokenLanguage.language(ofTitles: ["Dune", "Chapter 1", "Chapter 2", "Chapter 3"]) == nil)
    }
}
