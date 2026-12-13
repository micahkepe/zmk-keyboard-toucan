#pragma once

#include "util.h"
#include <lvgl.h>

struct battery_peripheral_status_state {
  uint8_t level;
};

void draw_battery_peripheral_status(lv_obj_t *canvas,
                                    const struct status_state *state);
