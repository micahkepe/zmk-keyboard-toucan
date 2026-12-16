/*
 * Right half: re-send the charging phantom key (position 42) once the central
 * has connected.
 *
 * ZMK v0.3's BLE split peripheral only notifies position *changes*, and the
 * central never reads the initial position state when it subscribes. A "key"
 * that is already held when the link comes up is therefore never reported.
 * That is always the case for the charging pin: plugging in USB with a flat
 * battery boots the half while charging, ~0.4 s in, before the central has
 * subscribed (send fails with -ENOTCONN).
 *
 * Re-sending a press the central already knows about is a no-op there, so
 * sending it a couple of times after connecting is harmless.
 */

#include <zephyr/devicetree.h>
#include <zephyr/kernel.h>
#include <zephyr/logging/log.h>

LOG_MODULE_DECLARE(zmk, CONFIG_ZMK_LOG_LEVEL);

#include <zmk/event_manager.h>
#include <zmk/events/position_state_changed.h>
#include <zmk/events/split_peripheral_status_changed.h>
#include <zmk/split/peripheral.h>

#if DT_NODE_EXISTS(DT_NODELABEL(kscan_charging))

// Must match RC(3,11) in toucan.dtsi's default_transform.
#define CHARGING_POSITION 42

static atomic_t charging;

static void resend_work_cb(struct k_work *work) {
    if (!atomic_get(&charging)) {
        return;
    }

    struct zmk_split_transport_peripheral_event ev = {
        .type = ZMK_SPLIT_TRANSPORT_PERIPHERAL_EVENT_TYPE_KEY_POSITION_EVENT,
        .data = {.key_position_event = {.position = CHARGING_POSITION, .pressed = true}},
    };
    int err = zmk_split_peripheral_report_event(&ev);
    LOG_DBG("Re-sent charging position %d: %d", CHARGING_POSITION, err);
}

// The central subscribed 0.02-3 s after connecting in testing; cover both.
static K_WORK_DELAYABLE_DEFINE(resend_early, resend_work_cb);
static K_WORK_DELAYABLE_DEFINE(resend_late, resend_work_cb);

static int charging_resend_listener(const zmk_event_t *eh) {
    const struct zmk_position_state_changed *pos = as_zmk_position_state_changed(eh);
    if (pos != NULL) {
        if (pos->position == CHARGING_POSITION) {
            atomic_set(&charging, pos->state);
        }
        return ZMK_EV_EVENT_BUBBLE;
    }

    const struct zmk_split_peripheral_status_changed *status =
        as_zmk_split_peripheral_status_changed(eh);
    if (status != NULL && status->connected) {
        k_work_reschedule(&resend_early, K_SECONDS(2));
        k_work_reschedule(&resend_late, K_SECONDS(6));
    }
    return ZMK_EV_EVENT_BUBBLE;
}

ZMK_LISTENER(toucan_charging_resend, charging_resend_listener);
ZMK_SUBSCRIPTION(toucan_charging_resend, zmk_position_state_changed);
ZMK_SUBSCRIPTION(toucan_charging_resend, zmk_split_peripheral_status_changed);

#endif // DT_NODE_EXISTS(DT_NODELABEL(kscan_charging))
