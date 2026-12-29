/* bolide_rtc_alarm: set, read and clear the Beluga PMIC RTC power-on alarm used to leave BAND mode.
 *
 * The watch has no python, perl, rtcwake or gcc, and rtc0 has no `wakealarm` sysfs node (qpnp-rtc registers
 * the RTC before it marks it wakeup-capable), so the PMIC RTC power-on alarm has to be set with the rtc-dev
 * ioctls.  This helper does exactly that and nothing else: it opens /dev/rtc0 read-only, issues the five
 * ioctls below, never writes the device, never reads or writes any other file.
 *
 *   bolide_rtc_alarm read          print the RTC time and the alarm the kernel holds
 *   bolide_rtc_alarm arm SECONDS   alarm = RTC time + SECONDS (60..28800), enable it, read it back
 *   bolide_rtc_alarm set EPOCH     alarm = EPOCH (RTC-domain seconds, must be in the future), enable it
 *   bolide_rtc_alarm clear         disable the alarm (the driver also zeroes the PMIC alarm register)
 *
 * Output, one line (the field names/format of /proc/driver/rtc for the last two):
 *   rtc_now=<s> alarm=<s> enabled=<0|1> alrm_time=HH:MM:SS alrm_date=YYYY-MM-DD
 * All times are the RTC domain (the PMIC counter, not necessarily wall-clock time), as UTC seconds.
 * Exit status: 0 ok, 1 usage or ioctl error, 2 the read-back disagrees (arm/set/clear then disarm again).
 *
 */
#include <errno.h>
#include <fcntl.h>
#include <linux/rtc.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

#ifndef RTC_DEV
#define RTC_DEV "/dev/rtc0"
#endif
#ifdef RTC_FAKE
int fake_ioctl(int fd, unsigned long req, void *arg);
#define ioctl fake_ioctl
#endif

#define MIN_LEAD 60
#define MAX_LEAD 28800
#define MAX_EPOCH 0x7fffffffLL /* the PMIC counter is 32 bit; keep clear of a signed time_t overflow */

static int fail(const char *what)
{
	fprintf(stderr, "rtc_alarm: %s: %s\n", what, strerror(errno));
	return 1;
}

static long long to_secs(const struct rtc_time *t)
{
	struct tm tm;

	memset(&tm, 0, sizeof(tm));
	tm.tm_sec = t->tm_sec;
	tm.tm_min = t->tm_min;
	tm.tm_hour = t->tm_hour;
	tm.tm_mday = t->tm_mday;
	tm.tm_mon = t->tm_mon;
	tm.tm_year = t->tm_year;
	return (long long)timegm(&tm);
}

static void from_secs(long long s, struct rtc_time *t)
{
	time_t tt = (time_t)s;
	struct tm tm;

	gmtime_r(&tt, &tm);
	memset(t, 0, sizeof(*t));
	t->tm_sec = tm.tm_sec;
	t->tm_min = tm.tm_min;
	t->tm_hour = tm.tm_hour;
	t->tm_mday = tm.tm_mday;
	t->tm_mon = tm.tm_mon;
	t->tm_year = tm.tm_year;
	t->tm_wday = tm.tm_wday;
	t->tm_yday = tm.tm_yday;
}

/* Prints the kernel's view; returns 0 and stores the values, or 1 on an ioctl error. */
static int show(int fd, long long *now, long long *alarm, int *enabled)
{
	struct rtc_time t;
	struct rtc_wkalrm a;

	if (ioctl(fd, RTC_RD_TIME, &t))
		return fail("RTC_RD_TIME");
	if (ioctl(fd, RTC_WKALM_RD, &a))
		return fail("RTC_WKALM_RD");
	*now = to_secs(&t);
	*alarm = to_secs(&a.time);
	*enabled = a.enabled ? 1 : 0;
	printf("rtc_now=%lld alarm=%lld enabled=%d alrm_time=%02d:%02d:%02d alrm_date=%04d-%02d-%02d\n",
	       *now, *alarm, *enabled, a.time.tm_hour, a.time.tm_min, a.time.tm_sec,
	       a.time.tm_year + 1900, a.time.tm_mon + 1, a.time.tm_mday);
	return 0;
}

static int set_alarm(int fd, long long target)
{
	struct rtc_wkalrm a;
	long long now, alarm;
	int enabled;

	memset(&a, 0, sizeof(a));
	a.enabled = 1;
	from_secs(target, &a.time);
	if (ioctl(fd, RTC_WKALM_SET, &a))
		return fail("RTC_WKALM_SET");
	if (ioctl(fd, RTC_AIE_ON, 0)) {
		int rc = fail("RTC_AIE_ON");

		ioctl(fd, RTC_AIE_OFF, 0);
		return rc;
	}
	if (show(fd, &now, &alarm, &enabled)) {
		ioctl(fd, RTC_AIE_OFF, 0);
		return 1;
	}
	if (!enabled || alarm != target || target <= now) {
		fprintf(stderr, "rtc_alarm: read-back differs: wanted alarm=%lld enabled=1\n", target);
		ioctl(fd, RTC_AIE_OFF, 0);
		return 2;
	}
	return 0;
}

static int parse(const char *s, long long lo, long long hi, long long *v)
{
	char *end;

	errno = 0;
	*v = strtoll(s, &end, 10);
	return !errno && *s && !*end && *v >= lo && *v <= hi;
}

static int usage(void)
{
	fprintf(stderr, "usage: bolide_rtc_alarm read | arm SECONDS(%d..%d) | set EPOCH | clear\n", MIN_LEAD, MAX_LEAD);
	return 1;
}

int main(int argc, char **argv)
{
	long long arg = 0, now, alarm;
	int enabled, fd, rc;
	const char *cmd = argc > 1 ? argv[1] : "";

	if (!strcmp(cmd, "read") || !strcmp(cmd, "clear")) {
		if (argc != 2)
			return usage();
	} else if (!strcmp(cmd, "arm")) {
		if (argc != 3 || !parse(argv[2], MIN_LEAD, MAX_LEAD, &arg))
			return usage();
	} else if (!strcmp(cmd, "set")) {
		if (argc != 3 || !parse(argv[2], 1, MAX_EPOCH, &arg))
			return usage();
	} else {
		return usage();
	}

	fd = open(RTC_DEV, O_RDONLY);
	if (fd < 0)
		return fail("open " RTC_DEV);

	if (!strcmp(cmd, "read")) {
		rc = show(fd, &now, &alarm, &enabled);
	} else if (!strcmp(cmd, "clear")) {
		if (ioctl(fd, RTC_AIE_OFF, 0)) {
			rc = fail("RTC_AIE_OFF");
		} else {
			rc = show(fd, &now, &alarm, &enabled);
			if (!rc && enabled) {
				fprintf(stderr, "rtc_alarm: alarm still enabled after RTC_AIE_OFF\n");
				rc = 2;
			}
		}
	} else {
		struct rtc_time t;

		if (ioctl(fd, RTC_RD_TIME, &t)) {
			rc = fail("RTC_RD_TIME");
		} else {
			now = to_secs(&t);
			if (!strcmp(cmd, "arm"))
				arg += now;
			if (arg <= now || arg > MAX_EPOCH) {
				fprintf(stderr, "rtc_alarm: alarm %lld is not in the future of the RTC (%lld)\n", arg, now);
				rc = 1;
			} else {
				rc = set_alarm(fd, arg);
			}
		}
	}
	close(fd);
	return rc;
}
