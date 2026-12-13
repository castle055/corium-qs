// corium-pointer: keeps an idle virtual mouse plugged in.
//
// Hyprland only moves pointer focus while the seat has a mouse, and the
// stylus is sent to whatever surface has pointer focus. On this tablet the
// only mice are the keyboard dock's touchpad and mouse, so with the dock
// detached the stylus stays stuck on one surface: it can draw, but it can't
// press buttons anywhere else. Touch is unaffected (it has its own focus).
//
// This creates a uinput device that looks like a plain two-button mouse and
// never sends an event, so Hyprland always has a mouse and keeps moving
// pointer focus for the stylus. Delete this helper once Hyprland stops tying
// stylus focus to having a mouse.

#include <linux/uinput.h>

#include <fcntl.h>
#include <sys/file.h>
#include <sys/ioctl.h>
#include <unistd.h>

#include <cerrno>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>

namespace {

constexpr const char* deviceName = "Corium virtual pointer";

bool check(int result, const char* what)
{
    if (result >= 0)
        return true;
    std::fprintf(stderr, "corium-pointer: %s: %s\n", what, std::strerror(errno));
    return false;
}

// Only one copy should run, or every Hyprland restart would add another
// device. Returns false if another copy already holds the lock.
bool takeLock()
{
    const char* runtimeDir = std::getenv("XDG_RUNTIME_DIR");
    if (!runtimeDir || !*runtimeDir)
        return true; // No per-user directory to lock in; just run.

    const std::string path = std::string(runtimeDir) + "/corium-pointer.lock";
    // The descriptor stays open on purpose: the lock lasts until the process exits.
    const int fd = open(path.c_str(), O_RDWR | O_CREAT | O_CLOEXEC, 0600);
    if (!check(fd, "opening the lock file"))
        return true;
    if (flock(fd, LOCK_EX | LOCK_NB) < 0) {
        if (errno == EWOULDBLOCK)
            return false;
        check(-1, "locking the lock file");
    }
    return true;
}

} // namespace

int main()
{
    if (!takeLock()) {
        std::fprintf(stderr, "corium-pointer: already running\n");
        return 0;
    }

    // Block the exit signals before creating the device, so sigwait() below
    // receives them instead of the process dying without cleaning up.
    sigset_t exitSignals;
    sigemptyset(&exitSignals);
    sigaddset(&exitSignals, SIGINT);
    sigaddset(&exitSignals, SIGTERM);
    sigaddset(&exitSignals, SIGHUP);
    sigprocmask(SIG_BLOCK, &exitSignals, nullptr);

    const int fd = open("/dev/uinput", O_WRONLY | O_CLOEXEC);
    if (!check(fd, "opening /dev/uinput (is the udev rule from helpers/pointer installed?)"))
        return 1;

    // Relative X/Y plus a left button is what udev and libinput need to
    // classify the device as a mouse.
    const bool ok = check(ioctl(fd, UI_SET_EVBIT, EV_KEY), "enabling buttons")
        && check(ioctl(fd, UI_SET_KEYBIT, BTN_LEFT), "adding the left button")
        && check(ioctl(fd, UI_SET_KEYBIT, BTN_RIGHT), "adding the right button")
        && check(ioctl(fd, UI_SET_EVBIT, EV_REL), "enabling motion")
        && check(ioctl(fd, UI_SET_RELBIT, REL_X), "adding X motion")
        && check(ioctl(fd, UI_SET_RELBIT, REL_Y), "adding Y motion");
    if (!ok)
        return 1;

    uinput_setup setup {};
    setup.id.bustype = BUS_VIRTUAL;
    std::strncpy(setup.name, deviceName, UINPUT_MAX_NAME_SIZE - 1);
    if (!check(ioctl(fd, UI_DEV_SETUP, &setup), "describing the device")
        || !check(ioctl(fd, UI_DEV_CREATE), "creating the device"))
        return 1;

    // Nothing to do but exist. The kernel also removes the device if this
    // process is killed outright, since that closes the descriptor.
    int signal = 0;
    sigwait(&exitSignals, &signal);

    ioctl(fd, UI_DEV_DESTROY);
    close(fd);
    return 0;
}
