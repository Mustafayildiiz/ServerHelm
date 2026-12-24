package handler_test

// preference returns a valid preference as the app sends it.
func preference() obj {
	return obj{
		"push_enabled": true, "alert_kinds": list("cpu", "mem", "disk", "temp", "agent_offline", "service_down"),
		"quiet_start": nil, "quiet_end": nil, "timezone": "Europe/Istanbul",
	}
}
