#include "terminalscreen.h"
#include <QHash>
#include <algorithm>
#include <array>
#include <limits>

namespace {
// 仅替换标准 16 色。扩展索引色和前台程序设置的 RGB 保持原值。
constexpr std::array<QRgb,16> darkPalette={
    0xff354252,0xffef8895,0xff81caa0,0xffe6bf77,0xff83abf2,0xffc7a6e4,0xff78c9ca,0xffd9e3ed,
    0xff8292a5,0xffffa4ab,0xff9ee4b6,0xfff3d49a,0xffa4c4fc,0xffdbbcef,0xff98e0df,0xfff7f9fc};
constexpr std::array<QRgb,16> lightPalette={
    0xff25384c,0xff9e3449,0xff26684b,0xff87530c,0xff355d9f,0xff754f92,0xff246a73,0xff53657b,
    0xff65788d,0xffa73552,0xff2d7153,0xff825517,0xff3f65a5,0xff825699,0xff286b70,0xff36485a};
VTermColor rgb(QColor color) {
    VTermColor value;vterm_color_rgb(&value,color.red(),color.green(),color.blue());return value;
}
}

TerminalScreen::TerminalScreen(QObject *parent):QObject(parent) {
    m_terminal=vterm_new(m_rows,m_columns);
    vterm_set_utf8(m_terminal,1);m_screen=vterm_obtain_screen(m_terminal);
    static const VTermScreenCallbacks callbacks={nullptr,nullptr,moveCursor,property,nullptr,nullptr,pushLine,popLine,nullptr};
    vterm_screen_set_callbacks(m_screen,&callbacks,this);
    vterm_screen_enable_altscreen(m_screen,1);
    vterm_screen_enable_reflow(m_screen,true);
    vterm_output_set_callback(m_terminal,[](const char *data,size_t length,void *user){
        auto *self=static_cast<TerminalScreen*>(user);
        if(self->m_batchedOutput)self->m_batchedOutput->append(data,qsizetype(length));
        else emit self->output(QByteArray(data,qsizetype(length)));
    },this);
    setLightTheme(false);
    vterm_screen_reset(m_screen,1);
}
TerminalScreen::~TerminalScreen(){vterm_free(m_terminal);}
void TerminalScreen::setLightTheme(bool light) {
    if(m_foreground.isValid() && m_lightTheme==light)return;
    m_lightTheme=light;
    m_foreground=QColor::fromRgb(light?0xff1c2b40:0xffe6edf5);
    m_background=QColor::fromRgb(light?0xfff7fafc:0xff0d1723);
    const auto fg=rgb(m_foreground),bg=rgb(m_background);
    vterm_screen_set_default_colors(m_screen,&fg,&bg);
    auto *state=vterm_obtain_state(m_terminal);
    const auto &palette=light?lightPalette:darkPalette;
    for(size_t i=0;i<palette.size();++i){
        const auto color=rgb(QColor::fromRgb(palette[i]));
        vterm_state_set_palette_color(state,int(i),&color);
    }
    emit changed();
}
void TerminalScreen::feed(const QByteArray &bytes) {
    vterm_input_write(m_terminal,bytes.constData(),size_t(bytes.size()));
    vterm_screen_flush_damage(m_screen);emit changed();
}
void TerminalScreen::resize(int columns,int rows) {
    columns=qBound(10,columns,400);rows=qBound(3,rows,160);
    if(columns==m_columns && rows==m_rows)return;
    emit contentsReset();
    m_columns=columns;m_rows=rows;m_offset=0;
    vterm_set_size(m_terminal,rows,columns);emit sizeChanged(columns,rows);emit changed();
}
void TerminalScreen::reset() {
    emit contentsReset();
    m_firstLine=0;m_history.clear();m_offset=0;
    auto *state=vterm_obtain_state(m_terminal);
    VTermValue off{};off.boolean=false;
    if(m_alternate)vterm_state_set_termprop(state,VTERM_PROP_ALTSCREEN,&off);
    vterm_state_set_termprop(state,VTERM_PROP_REVERSE,&off);
    vterm_screen_reset(m_screen,1);vterm_state_get_cursorpos(state,&m_cursor);
    emit changed();
}
void TerminalScreen::clearDisplay() {
    // 只在本地模拟器擦除画面，保留光标、交互模式及子进程。
    emit contentsReset();m_firstLine=0;m_history.clear();m_offset=0;
    feed("\x1b[2J");
}
void TerminalScreen::scroll(int lines) {
    const auto offset=m_alternate?0:int(qBound(qint64(0),qint64(m_offset)+lines,qint64(historySize())));
    if(offset==m_offset)return;
    m_offset=offset;emit changed();
}
void TerminalScreen::revealLine(qint64 row) {
    if(row<visibleBufferStart() || row>=liveTop()+m_rows || m_alternate)return;
    if(row>=viewportTop() && row<viewportTop()+m_rows && m_offset)return;
    const int offset=int(qBound(qint64(0),liveTop()-row+m_rows/3,qint64(historySize())));
    scroll(offset-m_offset);
}
int TerminalScreen::moveCursor(VTermPos pos,VTermPos,int visible,void *user) {
    auto *self=static_cast<TerminalScreen*>(user);self->m_cursor=pos;self->m_visible=visible!=0;return 1;
}
int TerminalScreen::property(VTermProp property,VTermValue *value,void *user) {
    auto *self=static_cast<TerminalScreen*>(user);
    if(property==VTERM_PROP_ALTSCREEN){emit self->contentsReset();self->m_alternate=value->boolean!=0;self->m_offset=0;}
    if(property==VTERM_PROP_CURSORVISIBLE)self->m_visible=value->boolean!=0;
    return 1;
}
int TerminalScreen::pushLine(int columns,const VTermScreenCell *cells,void *user) {
    auto *self=static_cast<TerminalScreen*>(user);
    self->m_history.emplace_back(cells,cells+columns);
    if(self->m_history.size()>10000){self->m_history.pop_front();++self->m_firstLine;}
    if(self->m_offset)self->m_offset=qMin(self->m_offset+1,self->historySize());
    return 1;
}
int TerminalScreen::popLine(int columns,VTermScreenCell *cells,void *user) {
    auto *self=static_cast<TerminalScreen*>(user);if(self->m_history.empty())return 0;
    const auto &line=self->m_history.back();
    for(int i=0;i<columns;++i)cells[i]=i<int(line.size())?line[size_t(i)]:VTermScreenCell{};
    self->m_history.pop_back();return 1;
}
VTermScreenCell TerminalScreen::cell(int row,int column) const {
    VTermScreenCell result{};if(row<0||row>=m_rows||column<0||column>=m_columns)return result;
    return absoluteCell(viewportTop()+row,column);
}
VTermScreenCell TerminalScreen::absoluteCell(qint64 row,int column) const {
    VTermScreenCell result{};result.fg.type=VTERM_COLOR_DEFAULT_FG;result.bg.type=VTERM_COLOR_DEFAULT_BG;
    if(row<m_firstLine || row>=m_firstLine+historySize()+m_rows || column<0 || column>=m_columns)return result;
    const auto absolute=row-m_firstLine;
    if(absolute<historySize()) {
        const auto &line=m_history[size_t(absolute)];
        return column<int(line.size())?line[size_t(column)]:result;
    }
    vterm_screen_get_cell(m_screen,{int(absolute-historySize()),column},&result);return result;
}
QString TerminalScreen::text(const VTermScreenCell &cell) {
    QString result;
    if(cell.chars[0]==std::numeric_limits<uint32_t>::max())return result;
    for(const auto code:cell.chars){if(!code)break;const char32_t scalar=char32_t(code);result+=QString::fromUcs4(&scalar,1);}
    return result;
}
QString TerminalScreen::lineText(int row) const {
    QString result;
    for(int column=0;column<m_columns;++column){const auto value=cell(row,column);const auto part=text(value);result+=part.isEmpty()?(value.chars[0]==0?QString(" "):QString()):part;}
    while(result.endsWith(' '))result.chop(1);
    return result;
}
QList<TerminalScreen::Match> TerminalScreen::findMatches(const QString &query,qint64 firstRow) const {
    QList<Match> matches;
    if(query.isEmpty())return matches;
    QList<int> columns;
    columns.reserve(m_columns);
    for(qint64 row=qMax(firstRow,visibleBufferStart());row<liveTop()+m_rows;++row){
        QString line;
        line.reserve(m_columns);
        columns.clear();
        for(int column=0;column<m_columns;++column){
            const auto value=absoluteCell(row,column);
            if(value.chars[0]==std::numeric_limits<uint32_t>::max())continue;
            auto part=value.attrs.conceal?QString():text(value);
            if(part.isEmpty())part=QStringLiteral(" ");
            line+=part;
            for(qsizetype i=0;i<part.size();++i)columns.append(column);
        }
        while(line.endsWith(' '))line.chop(1);
        for(qsizetype start=0;;){
            const auto found=line.indexOf(query,start,Qt::CaseInsensitive);
            if(found<0)break;
            start=found+query.size();
            matches.append({row,columns.at(found),columns.at(start-1)});
        }
    }
    return matches;
}
QVariantList TerminalScreen::cells() const {
    QVariantList result;result.reserve(m_rows*m_columns);
    for(int row=0;row<m_rows;++row)for(int column=0;column<m_columns;++column){
        auto value=cell(row,column);if(value.chars[0]==std::numeric_limits<uint32_t>::max())continue;
        const auto color=[this](VTermColor value,const QColor &fallback){
            // 历史中的默认色仍保留 libvterm 的标记，不使用存档时的 RGB。
            if(value.type&VTERM_COLOR_DEFAULT_MASK)return fallback;
            vterm_screen_convert_color_to_rgb(m_screen,&value);
            return QColor(value.rgb.red,value.rgb.green,value.rgb.blue);
        };
        QColor fg=color(value.fg,m_foreground),bg=color(value.bg,m_background);
        if(value.attrs.reverse)std::swap(fg,bg);
        result.append(QVariantMap{{"row",row},{"column",column},{"text",value.attrs.conceal?QString():text(value)},
            {"width",qMax(1,int(value.width))},{"foreground",fg},{"background",bg},{"bold",bool(value.attrs.bold)},
            {"italic",bool(value.attrs.italic)},{"underline",bool(value.attrs.underline)}});
    }return result;
}
QString TerminalScreen::selection(int startRow,int startColumn,int endRow,int endColumn) const {
    return absoluteSelection(viewportTop()+startRow,startColumn,viewportTop()+endRow,endColumn);
}
QString TerminalScreen::absoluteSelection(qint64 startRow,int startColumn,qint64 endRow,int endColumn) const {
    if(startRow>endRow || (startRow==endRow && startColumn>endColumn)){std::swap(startRow,endRow);std::swap(startColumn,endColumn);}
    if(startRow<m_firstLine || endRow>=m_firstLine+historySize()+m_rows)return {};
    QStringList lines;
    for(qint64 row=startRow;row<=endRow;++row){
        QString line;
        for(int column=row==startRow?qMax(0,startColumn):0;column<=(row==endRow?qMin(endColumn,m_columns-1):m_columns-1);++column){
            const auto value=absoluteCell(row,column);
            if(value.chars[0]==std::numeric_limits<uint32_t>::max())continue;
            const auto part=value.attrs.conceal?QString():text(value);
            line+=part.isEmpty()?QStringLiteral(" "):part;
        }
        while(line.endsWith(' '))line.chop(1);
        lines.append(line);
    }return lines.join('\n');
}
void TerminalScreen::key(int key,int modifiers,const QString &text) {
    m_offset=0;
    const QHash<int,VTermKey> keys={{Qt::Key_Return,VTERM_KEY_ENTER},{Qt::Key_Enter,VTERM_KEY_ENTER},{Qt::Key_Tab,VTERM_KEY_TAB},
        {Qt::Key_Backtab,VTERM_KEY_TAB},{Qt::Key_Backspace,VTERM_KEY_BACKSPACE},{Qt::Key_Escape,VTERM_KEY_ESCAPE},
        {Qt::Key_Up,VTERM_KEY_UP},{Qt::Key_Down,VTERM_KEY_DOWN},{Qt::Key_Left,VTERM_KEY_LEFT},{Qt::Key_Right,VTERM_KEY_RIGHT},
        {Qt::Key_Insert,VTERM_KEY_INS},{Qt::Key_Delete,VTERM_KEY_DEL},{Qt::Key_Home,VTERM_KEY_HOME},{Qt::Key_End,VTERM_KEY_END},
        {Qt::Key_PageUp,VTERM_KEY_PAGEUP},{Qt::Key_PageDown,VTERM_KEY_PAGEDOWN}};
    VTermModifier mods=VTermModifier(((modifiers&Qt::ShiftModifier)?VTERM_MOD_SHIFT:0)|((modifiers&Qt::AltModifier)?VTERM_MOD_ALT:0)|((modifiers&Qt::ControlModifier)?VTERM_MOD_CTRL:0));
    if(keys.contains(key))vterm_keyboard_key(m_terminal,keys.value(key),mods);
    else if(key>=Qt::Key_F1 && key<=Qt::Key_F35)vterm_keyboard_key(m_terminal,VTermKey(VTERM_KEY_FUNCTION(key-Qt::Key_F1+1)),mods);
    else if(modifiers&Qt::ControlModifier && key>=Qt::Key_A && key<=Qt::Key_Z)vterm_keyboard_unichar(m_terminal,uint32_t('a'+key-Qt::Key_A),mods);
    else for(const auto scalar:text.toUcs4())vterm_keyboard_unichar(m_terminal,scalar,mods);
    emit changed();
}
void TerminalScreen::paste(const QString &text) {
    if(text.isEmpty())return;
    QByteArray outputBytes;
    outputBytes.reserve(text.size());
    m_batchedOutput=&outputBytes;
    m_offset=0;vterm_keyboard_start_paste(m_terminal);
    for(const auto scalar:text.toUcs4())vterm_keyboard_unichar(m_terminal,scalar,VTERM_MOD_NONE);
    vterm_keyboard_end_paste(m_terminal);
    m_batchedOutput=nullptr;
    if(!outputBytes.isEmpty())emit output(outputBytes);
    emit changed();
}
