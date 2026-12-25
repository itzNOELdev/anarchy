#pragma once

#include <QString>
#include <QStringList>
#include <functional>

// Opens or closes ports ("22/tcp", "6000-6010/udp") in the running firewall's
// default zone, now and for the next boots, and returns an error message, or
// nothing when it worked. Tests hand the store a fake one.
using PortWriter = std::function<QString(bool open, const QStringList &ports)>;

// The real one: straight to firewalld over the system bus. firewalld asks for
// the password itself, and polkit remembers the answer for as long as the same
// program keeps asking, so a few changes in a row need it once. Each
// firewall-cmd would be a new program, and ask again.
QString writeFirewallPorts(bool open, const QStringList &ports);
