package com.dhadda.expense

import android.content.Intent

/**
 * Static launcher shortcuts (res/xml/shortcuts.xml).
 *
 * Each shortcut has its own intent action and an `dhadda_shortcut_id` extra.
 * Both are mapped to the quick-action strings the Flutter shell already
 * receives over the `expense/widget_actions` channel (lib/app_shortcuts.dart).
 * Widget taps keep using the older `dhadda_quick_action` extra, handled by
 * [MainActivity].
 */
object AppShortcuts {
    const val ACTION_ADD_EXPENSE = "com.dhadda.expense.shortcut.ADD_EXPENSE"
    const val ACTION_LINK_TO_PC = "com.dhadda.expense.shortcut.LINK_TO_PC"
    const val ACTION_WIDGETS = "com.dhadda.expense.shortcut.WIDGETS"
    const val ACTION_SHOW_QR = "com.dhadda.expense.shortcut.SHOW_QR"

    const val EXTRA_SHORTCUT_ID = "dhadda_shortcut_id"
    const val ID_ADD_EXPENSE = "add_expense"
    const val ID_LINK_TO_PC = "link_to_pc"
    const val ID_WIDGETS = "widgets"
    const val ID_SHOW_QR = "show_qr"

    // Dart quick-action values, mirrored in lib/app_shortcuts.dart.
    private const val QUICK_ADD_EXPENSE = "expense"
    private const val QUICK_LINK_TO_PC = "link_to_pc"
    private const val QUICK_WIDGETS = "widgets"
    private const val QUICK_SHOW_QR = "show_qr"

    /** Null for any intent that is not one of our remaining shortcuts. */
    fun quickAction(intent: Intent): String? {
        val byAction = when (intent.action) {
            ACTION_ADD_EXPENSE -> QUICK_ADD_EXPENSE
            ACTION_LINK_TO_PC -> QUICK_LINK_TO_PC
            ACTION_WIDGETS -> QUICK_WIDGETS
            ACTION_SHOW_QR -> QUICK_SHOW_QR
            else -> null
        }
        if (byAction != null) return byAction
        return when (intent.getStringExtra(EXTRA_SHORTCUT_ID)) {
            ID_ADD_EXPENSE -> QUICK_ADD_EXPENSE
            ID_LINK_TO_PC -> QUICK_LINK_TO_PC
            ID_WIDGETS -> QUICK_WIDGETS
            ID_SHOW_QR -> QUICK_SHOW_QR
            else -> null
        }
    }
}
