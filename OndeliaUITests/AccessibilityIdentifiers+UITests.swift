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
        static let playPauseButton = "player_play_pause_button"
        static let skipBackwardButton = "player_skip_backward_button"
        static let skipForwardButton = "player_skip_forward_button"
        static let previousChapterButton = "player_previous_chapter_button"
        static let nextChapterButton = "player_next_chapter_button"
        static let progressSlider = "player_progress_slider"
        static let speedControl = "player_speed_control"
        static let chaptersButton = "player_chapters_button"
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
        static let upNextSeparate = "up_next_separate"
        static let upNextRemoveGroup = "up_next_remove_group"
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
        static let heroBook = "library_hero_book"
        static let searchResult = "search_result"
        static let hardcoverSignInButton = "library_hardcover_sign_in"
        static let heroPlayButton = "library_hero_play_button"
        static let upNextRow = "library_up_next_row"
        static let collectionsSegment = "library_collections_segment"
        static let seeAllCollections = "library.seeAllCollections"
        static let collectionTitle = "collection_title"
        static let listenAfterRow = "collection_listen_after_row"
        static let collectionUpNextRow = "collection_up_next_row"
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