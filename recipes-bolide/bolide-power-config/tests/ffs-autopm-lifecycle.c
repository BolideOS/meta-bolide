/*
 * Lifecycle model for the FunctionFS UDC PM reference. ffs_autopm_update()
 * is extracted verbatim from the patched f_fs.c; the callbacks below mirror
 * the patch's call sites. FFS_GATE selects the default-off option.
 */
#include <assert.h>
#include <errno.h>
#include <stdbool.h>
#include <stdio.h>

#define spin_lock_irqsave(l, f) do { (void)(l); (f) = 0; assert(!*(l)); *(l) = 1; } while (0)
#define spin_unlock_irqrestore(l, f) do { (void)(f); assert(*(l)); *(l) = 0; } while (0)
typedef int spinlock_t;

struct ffs_data {
	spinlock_t autopm_lock;
	bool autopm_enabled, autopm_held;
	void *gadget;
	void *func;
};

static int usage, gets, puts_, fail_get;
static int usb_gadget_autopm_get_async(void *g)
{
	(void)g;
	if (fail_get)	/* the kernel helper rolls its own increment back */
		return -19;
	usage++;
	gets++;
	return 0;
}
static void usb_gadget_autopm_put_async(void *g)
{
	(void)g;
	assert(usage > 0);	/* underflow */
	usage--;
	puts_++;
}

#include "ffs_autopm_update.inc"

#ifndef FFS_GATE
#define FFS_GATE 0
#endif
#define IS_ENABLED_GATE (FFS_GATE)

static int events_enable, events_resume, eps_enabled, resume_errs;

/* Mirrors ffs_func_set_alt(); returns what composite would see. */
static int set_alt(struct ffs_data *f, void *func, int fail)
{
	int ret = 0;

	if (f->func) {
		eps_enabled = 0;
		f->func = NULL;
		if (IS_ENABLED_GATE)
			ffs_autopm_update(f, 0, false);
		else
			usb_gadget_autopm_put_async(f->gadget);
	}
	f->func = func;
	if (fail)
		return -12;
	eps_enabled = 1;
	if (IS_ENABLED_GATE) {
		ret = ffs_autopm_update(f, 1, true);
		if (ret) {
			eps_enabled = 0;
			f->func = NULL;
			ffs_autopm_update(f, 0, false);
		} else {
			events_enable++;
		}
	} else {
		events_enable++;
		usb_gadget_autopm_get_async(f->gadget);
	}
	return ret;
}
static void disable(struct ffs_data *f)
{
	if (f->func) {
		f->func = NULL;
		if (IS_ENABLED_GATE)
			ffs_autopm_update(f, 0, false);
		else
			usb_gadget_autopm_put_async(f->gadget);
	}
}
static void suspend(struct ffs_data *f)
{
	if (IS_ENABLED_GATE)
		ffs_autopm_update(f, -1, false);
}
static void resume(struct ffs_data *f)
{
	if (IS_ENABLED_GATE && ffs_autopm_update(f, -2, true))
		resume_errs++;
	events_resume++;	/* the bus did resume; the event is always sent */
}
static void unbind(struct ffs_data *f, void *func)
{
	if (f->func == func) {
		f->func = NULL;
		if (IS_ENABLED_GATE)
			ffs_autopm_update(f, 0, false);
	}
}

int main(void)
{
	struct ffs_data f = { .gadget = &f };
	void *A = (void *)1, *B = (void *)2;
	int i;

	if (!FFS_GATE) {
		/* stock: one get per enable, one put per disable, unbind leaks */
		set_alt(&f, A, 0); assert(usage == 1);
		suspend(&f); resume(&f); assert(usage == 1);
		disable(&f); assert(usage == 0);
		set_alt(&f, A, 0); unbind(&f, A); assert(usage == 1);
		printf("ffs autopm lifecycle ok (gate=0 stock semantics)\n");
		return 0;
	}

	assert(set_alt(&f, A, 0) == 0 && usage == 1 && events_enable == 1);
	suspend(&f); suspend(&f); assert(usage == 0);
	resume(&f); resume(&f); assert(usage == 1);
	for (i = 0; i < 100; i++) { suspend(&f); resume(&f); assert(usage == 1); }
	/* disconnect while suspended: no double put, no re-get on resume */
	suspend(&f); disable(&f); assert(usage == 0);
	resume(&f); assert(usage == 0);
	/* re-enable and repeated set_alt take exactly one reference */
	set_alt(&f, A, 0); set_alt(&f, A, 0); assert(usage == 1);
	/* bus reset while suspended */
	suspend(&f); set_alt(&f, A, 0); assert(usage == 1);
	/* failed enable: no get, later disable/resume must not underflow */
	disable(&f); set_alt(&f, A, 1); assert(usage == 0);
	resume(&f); disable(&f); assert(usage == 0);
	/* get fails (negative return): nothing held, later put/suspend safe */
	fail_get = 1; i = events_enable;
	assert(set_alt(&f, A, 0) == -19);
	assert(usage == 0 && !f.autopm_held && !f.func && !eps_enabled);
	assert(events_enable == i);	/* host never sees ENABLE */
	suspend(&f); resume(&f); disable(&f); assert(usage == 0);
	/* get fails on resume, then succeeds on a later resume */
	fail_get = 0; set_alt(&f, A, 0); suspend(&f);
	fail_get = 1; i = events_resume; resume(&f);
	assert(usage == 0 && resume_errs == 1 && events_resume == i + 1);
	fail_get = 0; resume(&f); assert(usage == 1);
	disable(&f); assert(usage == 0);
	/* inactive shared function unbinds while another is enabled */
	set_alt(&f, A, 0); unbind(&f, B); assert(usage == 1 && f.func == A);
	unbind(&f, A); assert(usage == 0);
	/* unbind while suspended */
	set_alt(&f, A, 0); suspend(&f); unbind(&f, A); assert(usage == 0);
	/* no gadget: enable fails with -ENODEV, nothing held or enabled */
	f.gadget = NULL; i = events_enable; resume(&f);
	assert(set_alt(&f, A, 0) == -ENODEV);
	assert(usage == 0 && !f.func && !eps_enabled && events_enable == i);
	disable(&f); assert(usage == 0);
	assert(gets == puts_);
	printf("ffs autopm lifecycle ok (gate=1 gets=%d)\n", gets);
	return 0;
}
