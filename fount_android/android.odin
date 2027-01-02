package fount_android

import "application"
import application_data "application/data"
import controls_data "controls/data"

open :: application.open
close :: application.close
quit :: application.quit
wait_event :: application.wait_event
translate :: application.translate

Event :: application_data.Event
Event_Kind :: application_data.Event_Kind
Point :: controls_data.Point
Touch :: controls_data.Touch
