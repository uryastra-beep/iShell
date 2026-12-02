// IShell TextKit: gives a QML TextEdit real character / paragraph formatting (QTextCursor on the TextEdit's own QTextDocument,
// so every change is part of the editor's undo stack). Without a selection the format is remembered and applied to the next typed text.
#pragma once
#include <QObject>
#include <QColor>
#include <QTextCharFormat>
#include <QTextDocument>
#include <QtQml/qqmlregistration.h>
#include <QQuickTextDocument>

class TextFormatter : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QQuickTextDocument *document READ document WRITE setDocument NOTIFY documentChanged)
    Q_PROPERTY(int selectionStart READ selectionStart WRITE setSelectionStart NOTIFY selectionChanged)
    Q_PROPERTY(int selectionEnd READ selectionEnd WRITE setSelectionEnd NOTIFY selectionChanged)
    Q_PROPERTY(int cursorPosition READ cursorPosition WRITE setCursorPosition NOTIFY selectionChanged)
    Q_PROPERTY(bool bold READ bold NOTIFY stateChanged)
    Q_PROPERTY(bool italic READ italic NOTIFY stateChanged)
    Q_PROPERTY(bool underline READ underline NOTIFY stateChanged)
    Q_PROPERTY(bool strike READ strike NOTIFY stateChanged)
    Q_PROPERTY(QString fontFamily READ fontFamily NOTIFY stateChanged)
    Q_PROPERTY(qreal fontSize READ fontSize NOTIFY stateChanged)
    Q_PROPERTY(QColor color READ color NOTIFY stateChanged)
    Q_PROPERTY(int alignment READ alignment NOTIFY stateChanged)      // 1 left, 2 right, 4 center, 8 justify (Qt::Alignment)
    Q_PROPERTY(int listStyle READ listStyle NOTIFY stateChanged)      // 0 none, 1 bullets, 2 numbers
    Q_PROPERTY(qreal lineHeight READ lineHeight NOTIFY stateChanged)  // 1.0 = single
public:
    explicit TextFormatter(QObject *parent = nullptr);
    QQuickTextDocument *document() const { return m_doc; }
    void setDocument(QQuickTextDocument *d);
    int selectionStart() const { return m_start; }
    int selectionEnd() const { return m_end; }
    int cursorPosition() const { return m_cursor; }
    void setSelectionStart(int v);
    void setSelectionEnd(int v);
    void setCursorPosition(int v);
    bool bold() const; bool italic() const; bool underline() const; bool strike() const;
    QString fontFamily() const; qreal fontSize() const; QColor color() const; int alignment() const; int listStyle() const; qreal lineHeight() const;

    Q_INVOKABLE void setBold(bool on);
    Q_INVOKABLE void setItalic(bool on);
    Q_INVOKABLE void setUnderline(bool on);
    Q_INVOKABLE void setStrike(bool on);
    Q_INVOKABLE void setFontFamily(const QString &f);
    Q_INVOKABLE void setFontSize(qreal pt);
    Q_INVOKABLE void setColor(const QColor &c);
    Q_INVOKABLE void setAlignment(int a);
    Q_INVOKABLE void setListStyle(int s);
    Q_INVOKABLE void setLineHeight(qreal h);
    Q_INVOKABLE void replaceText(int start, int end, const QString &text);   // keeps the character format of the replaced text and the paragraph style
    Q_INVOKABLE QString toHtml() const;
    Q_INVOKABLE int wordCount() const;
    Q_INVOKABLE int paragraphCount() const;

signals:
    void documentChanged();
    void selectionChanged();
    void stateChanged();

private slots:
    void onContentsChange(int pos, int removed, int added);
private:
    QTextDocument *doc() const { return m_doc ? m_doc->textDocument() : nullptr; }
    QTextCursor selCursor() const;
    QTextCharFormat currentFormat() const;
    void applyChar(const QTextCharFormat &f);
    QTextCharFormat m_pending;
    bool m_hasPending = false;
    int m_pendingPos = -1;
    bool m_applying = false;
    int m_start = 0, m_end = 0, m_cursor = 0;
    QQuickTextDocument *m_doc = nullptr;
};
