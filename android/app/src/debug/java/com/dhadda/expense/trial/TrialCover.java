package com.dhadda.expense.trial;

import java.util.Arrays;
import java.util.HashSet;
import java.util.Locale;
import java.util.Set;

/** Hides private details in a notice while keeping its shape. */
public final class TrialCover {
    private static final Set<String> ALLOWED = new HashSet<>(Arrays.asList((
            "dear customer user your you have has had been a an the of for from to in on at by via with and is was "
            + "will be not transaction payment paid pay sent send money received receive transferred transfer "
            + "successfully successful completed complete failed failure declined pending refund refunded reversed "
            + "cashback reward points bank withdraw withdrawal withdrawn deposit deposited load loaded topup top up "
            + "recharge bill balance available account wallet card qr code otp amount charge fee rs npr nrs inr usd "
            + "eur thank thanks using esewa khalti fonepay ime prabhupay connectips mobile merchant purchase "
            + "remarks ref reference id txn date time am pm dr cr debited credited request requested offer ltd"
    ).split(" ")));

    private TrialCover() {}

    public static String cover(String text) {
        if (text == null) return "";
        StringBuilder out = new StringBuilder(text.length());
        int i = 0;
        while (i < text.length()) {
            int c = text.codePointAt(i);
            if (Character.isLetter(c)) {
                int end = i + Character.charCount(c);
                while (end < text.length() && continuesWord(text.codePointAt(end))) {
                    end += Character.charCount(text.codePointAt(end));
                }
                String word = text.substring(i, end);
                if (ALLOWED.contains(word.toLowerCase(Locale.ROOT))) {
                    out.append(word);
                } else {
                    out.append(Character.isUpperCase(c) || Character.isTitleCase(c) ? "Xxxx" : "xxxx");
                }
                i = end;
            } else {
                if (Character.isDigit(c)) out.append('9');
                else out.appendCodePoint(c);
                i += Character.charCount(c);
            }
        }
        return out.toString();
    }

    /** Letters, combining marks and the invisible joiners used inside words. */
    private static boolean continuesWord(int c) {
        if (Character.isLetter(c) || c == 0x200C || c == 0x200D) return true;
        int type = Character.getType(c);
        return type == Character.NON_SPACING_MARK
                || type == Character.COMBINING_SPACING_MARK
                || type == Character.ENCLOSING_MARK;
    }
}
