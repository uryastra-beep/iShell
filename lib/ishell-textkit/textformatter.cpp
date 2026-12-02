#include "textformatter.h"
#include <QTextCursor>
#include <QTextBlock>
#include <QTextList>
#include <QTextBlockFormat>
#include <QRegularExpression>

TextFormatter::TextFormatter(QObject *parent) : QObject(parent) {}

void TextFormatter::setDocument(QQuickTextDocument *d) {
    if (m_doc == d) return;
    if (doc()) disconnect(doc(), nullptr, this, nullptr);
    m_doc = d;
    if (doc()) connect(doc(), &QTextDocument::contentsChange, this, &TextFormatter::onContentsChange);
    emit documentChanged(); emit stateChanged();
}

void TextFormatter::setSelectionStart(int v) { if (m_start == v) return; m_start = v; emit selectionChanged(); emit stateChanged(); }
void TextFormatter::setSelectionEnd(int v) { if (m_end == v) return; m_end = v; emit selectionChanged(); emit stateChanged(); }
void TextFormatter::setCursorPosition(int v) {
    if (m_cursor == v) return;
    m_cursor = v;
    if (m_hasPending && v != m_pendingPos) { m_hasPending = false; m_pending = QTextCharFormat(); }   // the caret moved: the remembered style no longer applies
    emit selectionChanged(); emit stateChanged();
}

QTextCursor TextFormatter::selCursor() const {
    QTextCursor c(doc());
    int s = qMin(m_start, m_end), e = qMax(m_start, m_end);
    if (s == e) c.setPosition(m_cursor);
    else { c.setPosition(s); c.setPosition(e, QTextCursor::KeepAnchor); }
    return c;
}

QTextCharFormat TextFormatter::currentFormat() const {
    if (!doc()) return QTextCharFormat();
    QTextCursor c(doc());
    int s = qMin(m_start, m_end), e = qMax(m_start, m_end);
    if (s != e) { c.setPosition(s + 1 <= e ? s + 1 : s); }   // format of the first selected character
    else c.setPosition(m_cursor);
    QTextCharFormat f = c.charFormat();
    if (m_hasPending && s == e) f.merge(m_pending);
    return f;
}

bool TextFormatter::bold() const { return currentFormat().fontWeight() >= QFont::DemiBold; }
bool TextFormatter::italic() const { return currentFormat().fontItalic(); }
bool TextFormatter::underline() const { return currentFormat().fontUnderline(); }
bool TextFormatter::strike() const { return currentFormat().fontStrikeOut(); }
QString TextFormatter::fontFamily() const {
    const QStringList fams = currentFormat().fontFamilies().toStringList();
    if (!fams.isEmpty()) return fams.first();
    return doc() ? doc()->defaultFont().family() : QString();
}
qreal TextFormatter::fontSize() const {
    const qreal p = currentFormat().fontPointSize();
    return p > 0 ? p : (doc() ? doc()->defaultFont().pointSizeF() : 12);
}
QColor TextFormatter::color() const {
    const QBrush b = currentFormat().foreground();
    return b.style() == Qt::NoBrush ? QColor() : b.color();
}
int TextFormatter::alignment() const {
    if (!doc()) return Qt::AlignLeft;
    QTextCursor c(doc()); c.setPosition(qMin(m_start, m_end) == qMax(m_start, m_end) ? m_cursor : qMin(m_start, m_end));
    const int a = int(c.blockFormat().alignment() & (Qt::AlignLeft | Qt::AlignRight | Qt::AlignHCenter | Qt::AlignJustify));
    return a ? a : int(Qt::AlignLeft);
}
int TextFormatter::listStyle() const {
    if (!doc()) return 0;
    QTextCursor c(doc()); c.setPosition(qMin(m_start, m_end) == qMax(m_start, m_end) ? m_cursor : qMin(m_start, m_end));
    QTextList *l = c.currentList();
    if (!l) return 0;
    return l->format().style() == QTextListFormat::ListDecimal ? 2 : 1;
}
qreal TextFormatter::lineHeight() const {
    if (!doc()) return 1.0;
    QTextCursor c(doc()); c.setPosition(qMin(m_start, m_end) == qMax(m_start, m_end) ? m_cursor : qMin(m_start, m_end));
    const QTextBlockFormat bf = c.blockFormat();
    if (bf.lineHeightType() == QTextBlockFormat::ProportionalHeight && bf.lineHeight() > 0) return bf.lineHeight() / 100.0;
    return 1.0;
}

void TextFormatter::applyChar(const QTextCharFormat &f) {
    if (!doc()) return;
    QTextCursor c = selCursor();
    if (c.hasSelection()) {
        c.mergeCharFormat(f);
    } else {
        m_pending.merge(f); m_hasPending = true; m_pendingPos = m_cursor;
    }
    emit stateChanged();
}

void TextFormatter::onContentsChange(int pos, int removed, int added) {
    Q_UNUSED(removed);
    if (m_applying || !m_hasPending || added <= 0 || !doc()) return;
    m_applying = true;
    QTextCursor c(doc());
    c.setPosition(pos); c.setPosition(pos + added, QTextCursor::KeepAnchor);
    c.mergeCharFormat(m_pending);
    m_pendingPos = pos + added;       // typing continues right after what was just inserted
    m_applying = false;
}

void TextFormatter::setBold(bool on) { QTextCharFormat f; f.setFontWeight(on ? QFont::Bold : QFont::Normal); applyChar(f); }
void TextFormatter::setItalic(bool on) { QTextCharFormat f; f.setFontItalic(on); applyChar(f); }
void TextFormatter::setUnderline(bool on) { QTextCharFormat f; f.setFontUnderline(on); applyChar(f); }
void TextFormatter::setStrike(bool on) { QTextCharFormat f; f.setFontStrikeOut(on); applyChar(f); }
void TextFormatter::setFontFamily(const QString &fam) { QTextCharFormat f; f.setFontFamilies(QStringList{fam}); applyChar(f); }
void TextFormatter::setFontSize(qreal pt) { if (pt < 1) return; QTextCharFormat f; f.setFontPointSize(pt); applyChar(f); }
void TextFormatter::setColor(const QColor &c) { QTextCharFormat f; f.setForeground(c); applyChar(f); }

void TextFormatter::setAlignment(int a) {
    if (!doc()) return;
    QTextCursor c = selCursor();
    QTextBlockFormat bf; bf.setAlignment(Qt::Alignment(a));
    c.mergeBlockFormat(bf);
    emit stateChanged();
}

void TextFormatter::setLineHeight(qreal h) {
    if (!doc()) return;
    QTextCursor c = selCursor();
    QTextBlockFormat bf;
    bf.setLineHeight(h * 100.0, QTextBlockFormat::ProportionalHeight);
    c.mergeBlockFormat(bf);
    emit stateChanged();
}

void TextFormatter::setListStyle(int s) {
    if (!doc()) return;
    QTextCursor c = selCursor();
    c.beginEditBlock();
    if (s == 0) {
        QTextBlock b = doc()->findBlock(qMin(c.position(), c.anchor()));
        const QTextBlock last = doc()->findBlock(qMax(c.position(), c.anchor()));
        while (b.isValid()) {
            if (QTextList *l = b.textList()) l->remove(b);
            QTextCursor bc(b); QTextBlockFormat bf = bc.blockFormat(); bf.setIndent(0); bc.setBlockFormat(bf);
            if (b == last) break;
            b = b.next();
        }
    } else {
        QTextListFormat lf;
        lf.setStyle(s == 2 ? QTextListFormat::ListDecimal : QTextListFormat::ListDisc);
        lf.setIndent(1);
        c.createList(lf);
    }
    c.endEditBlock();
    emit stateChanged();
}

void TextFormatter::replaceText(int start, int end, const QString &text) {
    if (!doc()) return;
    QTextCursor c(doc());
    c.setPosition(qMin(start, end) + (end > start ? 1 : 0));
    const QTextCharFormat f = c.charFormat();
    c.setPosition(qMin(start, end));
    c.setPosition(qMax(start, end), QTextCursor::KeepAnchor);
    c.beginEditBlock();
    c.insertText(text, f);
    c.endEditBlock();
}

QString TextFormatter::toHtml() const { return doc() ? doc()->toHtml() : QString(); }
int TextFormatter::wordCount() const {
    if (!doc()) return 0;
    const QString t = doc()->toPlainText();
    int n = 0; bool in = false;
    for (QChar ch : t) { if (ch.isSpace() || ch == QChar::ParagraphSeparator) in = false; else if (!in) { in = true; ++n; } }
    return n;
}
int TextFormatter::paragraphCount() const { return doc() ? doc()->blockCount() : 0; }
