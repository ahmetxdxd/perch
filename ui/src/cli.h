#pragma once
#include <QFileInfo>
#include <QStringList>
#include <cstdio>

#include "desktop/dbusapi.h"

// The command line: `perch open agents`, `perch run ...` talk to the running island.
namespace Cli {

inline constexpr auto kUsage = R"(usage: perch                    start the island
       perch toggle             open or close it
       perch open [TAB]         home, agents, ask, media, calendar, tools, focus,
                                system, settings
       perch ask [TEXT...]      ask your assistant
       perch focus [MINUTES]    start a focus round
       perch run ACTION [FILE...]   start one of your actions
       perch drop FILE...       put files into the tray
       perch event LINE...      add an event for today, like: Dentist 15:00-16:00
       perch say TEXT...        show a text for a moment
       perch settings           open the settings window
       perch hide | quit
       perch --version
)";

inline QStringList absolute(QStringList files)
{
    for (auto &f : files)
        f = QFileInfo(f).absoluteFilePath();
    return files;
}

// Runs a command against the running island. Returns the exit code.
inline int remote(const QStringList &args)
{
    const QString cmd = args.value(0);
    const QString rest = args.mid(1).join(' ');
    bool ok = false;
    if (cmd == "toggle" || cmd == "settings" || cmd == "hide" || cmd == "quit")
        ok = DbusApi::call(cmd);
    else if (cmd == "open")
        ok = DbusApi::call("open", {rest});
    else if (cmd == "ask")
        ok = DbusApi::call("ask", {rest});
    else if (cmd == "focus" && (rest.isEmpty() || rest.toInt() > 0))
        ok = DbusApi::call("focus", {rest.toInt()});
    else if (cmd == "run" && args.size() > 1)
        ok = DbusApi::call("run", {args[1], absolute(args.mid(2))});
    else if (cmd == "drop" && args.size() > 1)
        ok = DbusApi::call("drop", {absolute(args.mid(1))});
    else if (cmd == "event" && !rest.isEmpty())
        ok = DbusApi::call("addEvent", {rest});
    else if (cmd == "say" && !rest.isEmpty())
        ok = DbusApi::call("say", {rest});
    else {
        std::fputs(kUsage, cmd == "--help" || cmd == "-h" ? stdout : stderr);
        return cmd == "--help" || cmd == "-h" ? 0 : 2;
    }
    if (!ok)
        std::fputs(cmd == "run" ? "perch: no such action, or the island is not running\n"
                                : "perch: the island is not running\n", stderr);
    return ok ? 0 : 1;
}

} // namespace Cli
