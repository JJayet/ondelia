//
//  AccessibilityIdentifiers+UITests.swift
//  IsoraUITests
//
//  Created for UI Testing Support
//

import Foundation

/// Centralized accessibility identifiers for UI testing and VoiceOver support
enum AccessibilityIdentifiers {
    // MARK: - Player View
    enum Player {
        static let replayRecapRow = "player_replay_recap_row"
        /// The menu of the story so far.
        static let recapButton = "player_recap_button"
        static let playPauseButton = "player_play_pause_button"
        static let skipBackwardButton = "player_skip_backward_button"
        static let skipForwardButton = "player_skip_forward_button"
        static let previousChapterButton = "player_previous_chapter_button"
        static let nextChapterButton = "player_next_chapter_button"
        static let progressSlider = "player_progress_slider"
        static let speedControl = "player_speed_control"
        static let chaptersButton = "player_chapters_button"
        static let readAlong = "player_read_along"
        static let textTab = "player_text_tab"
        static let finish = "player_finish"
        static let finishLater = "player_finish_later"
        static let bookmarksButton = "player_bookmarks_button"
        /// The player's "···": bookmarks, the transcript and the audiobook's page.
        static let moreButton = "player_more_button"
        static let contentsCloseButton = "contents_close_button"
        static let bookmarksTab = "contents_bookmarks_tab"
        /// "Next: …", in the player and under its chapters.
        static let nextBookRow = "player_next_book_row"
        static let upNextCloseButton = "up_next_close_button"
        static let upNextRemoveBook = "up_next_remove_book"
        static let upNextGroup = "up_next_group"
        static let upNextRemove = "up_next_remove"
        static let upNextUndo = "up_next_undo"
        static let closeButton = "player_close_button"
        static let coverArt = "player_cover_art"
    }
    
    // MARK: - Library View
    enum Library {
        static let searchBar = "library_search_bar"
        static let sortButton = "library_sort_button"
        static let viewModeToggle = "library_view_mode_toggle"
        static let importButton = "library_import_button"
        static let audiobookCell = "library_audiobook_cell"
        /// The play/resume button on a book's detail screen.
        static let resumeButton = "book_detail_resume_button"
        /// The cover on that screen: opens the player once the book is loaded.
        static let openPlayerButton = "book_detail_open_player_button"
        static let chaptersRow = "book_detail_chapters_row"
        static let undoSeekRow = "book_detail_undo_seek_row"
        static let undoReadMark = "library_undo_read_mark"
        static let heroBook = "library_hero_book"
        static let searchResult = "search_result"
        static let hardcoverSignInButton = "library_hardcover_sign_in"
        static let heroPlayButton = "library_hero_play_button"
        static let upNextRow = "library_up_next_row"
        static let librarianButton = "library_librarian_button"
        static let collectionsSegment = "library_collections_segment"
        static let seeAllCollections = "library.seeAllCollections"
        static let collectionTitle = "collection_title"
        static let listenAfterRow = "collection_listen_after_row"
        static let sideStories = "collection_side_stories"
        static let addServerCollection = "library.addServerCollection"
        static let streamAllButton = "library.streamAll"
        static let wantVolume = "collection_want_volume"
        static let seriesLine = "collection_series_line"
        static let seriesOption = "collection_series_option"
    }
    
    // MARK: - The Librarian
    enum Librarian {
        static let messageField = "librarian_message_field"
        static let sendButton = "librarian_send"
        static let stopButton = "librarian_stop"
        static let dictateButton = "librarian_dictate"
        static let retryButton = "librarian_retry"
        static let collectionRow = "librarian.collectionRow"
        static let reply = "librarian_reply"
        static let answer = "librarian_answer"
        static let startButton = "librarian_start"
        static let listenAfterButton = "librarian_listen_after"
        static let wantToReadButton = "librarian_want_to_read"
        static let tastesButton = "librarian_tastes"
        static let forgetButton = "librarian_forget"
        static let startOverButton = "librarian_start_over"
        static let historyButton = "librarian_history"
        static let historyRow = "librarian_history_row"
        static let settingsToggle = "settings_librarian_toggle"
    }

    // MARK: - About the Book
    enum Tidbits {
        static let closeButton = "tidbits_close"
        static func personRow(_ id: String) -> String { "tidbits_person_\(id)" }
    }

    // MARK: - ChatGPT
    enum ChatGPT {
        static let connectButton = "chatgpt_connect"
        static let continueButton = "chatgpt_continue"
        static let accountRow = "settings_chatgpt_row"
        static let closeButton = "chatgpt_close"
        static let gotItButton = "chatgpt_got_it"
        static let usageLink = "chatgpt_usage"
    }

    // MARK: - Recap
    enum Recap {
        static let startButton = "recap_start"
        static let playPauseButton = "recap_play_pause"
        static let skipButton = "recap_skip"
        static let closeButton = "recap_close"
        static let settingsButton = "recap_settings"
        static let questionButton = "recap_question"
        static let questionField = "recap_question_field"
        static let questionCloseButton = "recap_question_close"
        static let passageButton = "recap_passage"
        static let storyTab = "recap_tab_story"
        static let plotTab = "recap_tab_plot"
        static let plotline = "recap_plotline"
        static let peopleTab = "recap_tab_people"
        static let chaptersTab = "recap_tab_chapters"
        /// The audiobook page's row for the chapter notes, and what the notes offer.
        static let notesRow = "chapter_notes_row"
        static let fixNameButton = "chapter_notes_fix_name"
        static let nameField = "chapter_notes_name_field"
        static let prepareButton = "chapter_notes_prepare"
        static let settingsRow = "settings_recap_row"
        static let settingsToggle = "settings_recap_toggle"
        static let settingsCloseButton = "settings_recap_close"
    }

    // MARK: - Want to Read
    enum WantToRead {
        static let segment = "library_want_to_read_segment"
        static let row = "want_to_read_row"
        static let importButton = "want_to_read_import"
        static let removeButton = "want_to_read_remove"
        /// The news that a wanted book came, or the question whether it did.
        static let arrivalCard = "wanted_arrival_card"
        static let startButton = "wanted_arrival_start"
        static let listenAfterButton = "wanted_arrival_listen_after"
        static let laterButton = "wanted_arrival_later"
        static let confirmButton = "wanted_arrival_confirm"
        static let declineButton = "wanted_arrival_decline"
        static let undoButton = "wanted_arrival_undo"
    }

    // MARK: - Mini Player
    enum MiniPlayer {
        static let container = "mini_player_container"
        static let playPauseButton = "mini_player_play_pause_button"
    }
    
    // MARK: - Stats
    enum Statistics {
        static let listeningTotal = "stats_listening_total"
        static let finishedRow = "stats_finished_row"
        static let yearRow = "stats_year_row"
    }

    // MARK: - Tab Bar
    enum TabBar {
        static let libraryTab = "tab_bar_library"
        static let upNextTab = "tab_bar_up_next"
        static let wantToReadTab = "tab_bar_want_to_read"
        static let librarianTab = "tab_bar_librarian"
        static let settingsTab = "tab_bar_settings"
    }
    
    // MARK: - Home Screen
    enum HomeScreen {
        static let mainContent = "home_main_content"
        static let welcomeMessage = "home_welcome_message"
    }
    
    // MARK: - Settings
    enum Settings {
        static let themeToggle = "settings_theme_toggle"
        static let speedSetting = "settings_speed_setting"
        static let skipIntervalSetting = "settings_skip_interval"
        static let category = "settings_category_"
    }
    
    // MARK: - Widgets
    enum Widgets {
        static let nowPlayingWidget = "widget_now_playing"
        static let libraryWidget = "widget_library"
    }
}