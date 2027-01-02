package fount_sdl

import "window"
import "events"
import "platform"
import device_data "device/data"
import window_data "window/data"
import events_data "events/data"

Device :: device_data.Device
Window :: window_data.Window
Event :: events_data.Event

create_swapchain :: platform.create_swapchain
destroy_swapchain :: platform.destroy_swapchain

open :: window.open
close :: window.close
quit :: events.quit
wait_event :: events.wait_event
poll_event :: events.poll_event
