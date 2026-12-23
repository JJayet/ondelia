//
//  AutoSleepTimerTests.swift
//  IsoraTests
//

import LibraryModels
import Testing
import Foundation
@testable import Isora

@MainActor
@Suite("Automatic sleep timer", .serialized, .tags(.manager))
struct AutoSleepTimerTests {
    private let defaults = UserDefaults.standard
    private let manager = GlobalAudioManager.shared

    private func reset() {
        manager.cancelSleepTimer()
        defaults.removeObject(forKey: GlobalAudioManager.autoSleepTimerKey)
        defaults.removeObject(forKey: GlobalAudioManager.lastSleepTimerSecondsKey)
        defaults.removeObject(forKey: GlobalAudioManager.lastSleepTimerEndOfChapterKey)
    }

    @Test("Off: play starts no timer")
    func disabled() {
        reset()
        manager.startAutomaticSleepTimerIfEnabled()
        #expect(manager.sleepTimeRemaining == 0)
        reset()
    }

    @Test("On: play repeats the last chosen duration, and never restarts a running one")
    func repeatsLastDuration() {
        reset()
        manager.setSleepTimer(600)
        manager.cancelSleepTimer()
        defaults.set(true, forKey: GlobalAudioManager.autoSleepTimerKey)

        manager.startAutomaticSleepTimerIfEnabled()
        #expect(manager.sleepTimeRemaining == 600)

        manager.setSleepTimer(300)
        manager.startAutomaticSleepTimerIfEnabled()
        #expect(manager.sleepTimeRemaining == 300)
        reset()
    }

    @Test("On with nothing chosen yet: 15 minutes")
    func defaultDuration() {
        reset()
        defaults.set(true, forKey: GlobalAudioManager.autoSleepTimerKey)
        manager.startAutomaticSleepTimerIfEnabled()
        #expect(manager.sleepTimeRemaining == 900)
        reset()
    }

    @Test("Opening another book cancels an end-of-chapter timer, not a timed one")
    func otherBookCancelsChapterTimer() {
        reset()
        defer {
            manager.unload()
            reset()
        }
        manager.setSleepTimer(600)
        manager.loadAudiobook(AudiobookModel(title: "First", duration: 3600))
        #expect(manager.sleepTimer != nil)

        manager.sleepChapterEnd = 100
        manager.loadAudiobook(AudiobookModel(title: "Second", duration: 3600))

        #expect(manager.sleepChapterEnd == nil)
        #expect(manager.sleepTimer == nil)
    }

    @Test("Adding minutes lengthens a running timer and leaves the remembered length alone")
    func extends() {
        reset()
        manager.extendSleepTimer(by: 300)
        #expect(manager.sleepTimer == nil)

        manager.setSleepTimer(600)
        manager.extendSleepTimer(by: 300)
        #expect(manager.sleepTimeRemaining == 900)
        #expect(GlobalAudioManager.lastSleepTimerSeconds == 600)
        reset()
    }

    @Test("A shake starts a timed one again from its full length")
    func restarts() {
        reset()
        manager.setSleepTimer(600)
        manager.sleepTimeRemaining = 4
        manager.restartSleepTimer()
        #expect(manager.sleepTimeRemaining == 600)
        reset()
    }

    @Test("One more chapter moves the stop to the next chapter's end, until there is none")
    func oneMoreChapter() {
        reset()
        defer {
            manager.unload()
            reset()
        }
        let book = AudiobookModel(title: "Chaptered", duration: 300)
        book.chapters = (0..<3).map {
            ChapterModel(
                title: "\($0)", chapterNumber: Int16($0 + 1),
                startTime: Double($0) * 100, endTime: Double($0 + 1) * 100
            )
        }
        manager.loadAudiobook(book)
        manager.setSleepTimer(100)
        manager.sleepChapterEnd = 100

        manager.extendSleepTimerByChapter()
        #expect(manager.sleepChapterEnd == 200)
        manager.extendSleepTimerByChapter()
        #expect(manager.sleepChapterEnd == 300)
        #expect(manager.chapterEndAfterSleep == nil)
        manager.extendSleepTimerByChapter()
        #expect(manager.sleepChapterEnd == 300)
    }
}
