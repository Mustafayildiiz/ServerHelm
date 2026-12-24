package handler_test

import (
	"reflect"
	"testing"
	"time"

	"github.com/google/uuid"
)

// fields returns the validation messages of a 422 answer.
func (r response) fields() obj {
	r.t.Helper()
	fields, _ := r.wantError(422, "validation_failed")["fields"].(obj)
	return fields
}

func TestAlertRules(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	path := "/api/v1/servers/" + id + "/alert-rules"
	rules := func() []any {
		return e.do("GET", path, owner.access, nil).want(200).json()["items"].([]any)
	}

	// The default rules, in the order of the module document.
	var got []any
	for _, item := range rules() {
		rule := item.(obj)
		if rule["server_id"] != id || rule["service_id"] != nil {
			t.Errorf("rule = %v", rule)
		}
		got = append(got, list(rule["metric"], rule["operator"], rule["threshold"], rule["duration_s"], rule["severity"], rule["enabled"]))
	}
	if want := list(
		list("cpu", "gt", 90.0, 300.0, "warning", true),
		list("mem", "gt", 85.0, 300.0, "warning", true),
		list("disk", "gt", 90.0, 300.0, "critical", true),
		list("temp", "gt", 75.0, 300.0, "warning", false),
		list("agent_offline", nil, nil, 120.0, "critical", true),
		list("service_down", nil, nil, 10.0, "critical", true),
	); !reflect.DeepEqual(got, want) {
		t.Errorf("default rules =\n%v, want\n%v", got, want)
	}

	// A new rule is enabled unless it says otherwise.
	e.clk.Advance(time.Second)
	started := e.clk.Now()
	created := e.doFrom("192.0.2.60", "POST", path, owner.access, obj{
		"metric": "temp", "operator": "lt", "threshold": 4.5, "duration_s": 60, "severity": "critical",
	}).want(201).json()
	ruleID, _ := created["id"].(string)
	want := obj{
		"id": ruleID, "server_id": id, "service_id": nil, "metric": "temp", "operator": "lt", "threshold": 4.5,
		"duration_s": 60.0, "severity": "critical", "enabled": true,
	}
	if !reflect.DeepEqual(created, want) {
		t.Errorf("created rule = %v, want %v", created, want)
	}
	e.clk.Advance(time.Second)
	service := e.service(id, "minecraft", "running")
	forService := e.do("POST", path, owner.access, obj{
		"metric": "service_down", "service_id": service, "operator": nil, "threshold": nil, "duration_s": 10, "severity": "warning", "enabled": false,
	}).want(201).json()
	if forService["service_id"] != service || forService["enabled"] != false {
		t.Errorf("rule for a service = %v", forService)
	}

	// A patch changes what it names. What is null stays.
	rule := "/api/v1/alert-rules/" + ruleID
	want["threshold"], want["severity"], want["enabled"] = 5.0, "warning", false
	patched := e.do("PATCH", rule, owner.access, obj{"threshold": 5, "severity": "warning", "enabled": false, "operator": nil}).want(200).json()
	if !reflect.DeepEqual(patched, want) {
		t.Errorf("patched rule = %v, want %v", patched, want)
	}
	for _, same := range []obj{{}, {"threshold": 5, "duration_s": 60}} {
		if v := e.do("PATCH", rule, owner.access, same).want(200).json(); !reflect.DeepEqual(v, want) {
			t.Errorf("rule after an empty patch = %v", v)
		}
	}
	e.clk.Advance(time.Second)
	want["operator"], want["duration_s"] = "gt", 3600.0
	if v := e.do("PATCH", rule, owner.access, obj{"operator": "gt", "duration_s": 3600}).want(200).json(); !reflect.DeepEqual(v, want) {
		t.Errorf("patched rule = %v, want %v", v, want)
	}
	if items := rules(); len(items) != 8 || !reflect.DeepEqual(items[6], any(want)) {
		t.Errorf("rules = %v", items)
	}

	e.clk.Advance(time.Second)
	e.do("DELETE", rule, owner.access, nil).want(204)
	e.do("DELETE", rule, owner.access, nil).wantError(404, "not_found")
	e.do("PATCH", rule, owner.access, obj{"enabled": true}).wantError(404, "not_found")
	if n := len(rules()); n != 7 {
		t.Errorf("%d rules are left, want 7", n)
	}

	row := func(second int, action string, metadata obj) auditRow {
		return auditRow{Actor: &owner.userID, Server: &id, Target: &ruleID, Action: action, Result: "success", Type: "alert_rule", Metadata: metadata, CreatedAt: started.Add(time.Duration(second) * time.Second)}
	}
	change := func(old, updated any) obj { return obj{"old": old, "new": updated} }
	audit := e.auditRows(`target_id = $1`, ruleID)
	if len(audit) != 4 || audit[0].IP != "192.0.2.60" {
		t.Fatalf("audit records = %+v", audit)
	}
	for i := range audit {
		audit[i].IP = ""
	}
	if want := []auditRow{
		row(0, "alert_rule.created", obj{"metric": "temp"}),
		row(1, "alert_rule.updated", obj{"metric": "temp", "changes": obj{
			"threshold": change(4.5, 5.0), "severity": change("critical", "warning"), "enabled": change(true, false),
		}}),
		row(2, "alert_rule.updated", obj{"metric": "temp", "changes": obj{"operator": change("lt", "gt"), "duration_s": change(60.0, 3600.0)}}),
		row(3, "alert_rule.deleted", obj{"metric": "temp"}),
	}; !reflect.DeepEqual(audit, want) {
		t.Errorf("audit records =\n%+v, want\n%+v", audit, want)
	}
}

func TestAlertRuleInput(t *testing.T) {
	t.Parallel()
	e := newEnv(t)
	owner := e.registerVerified("a@serverhelm.test")
	id := e.createServer(owner, "Ev")
	path := "/api/v1/servers/" + id + "/alert-rules"
	foreign := e.service(e.createServer(owner, "Diğer"), "minecraft", "running")
	const (
		invalid    = "Geçersiz değer."
		percent    = "Eşik 1-100 arasında olmalı."
		celsius    = "Eşik 1-120 arasında olmalı."
		metricTime = "Süre 60-3600 saniye arasında olmalı."
	)
	metric := func(kind string, threshold any, durationS int) obj {
		return obj{"metric": kind, "operator": "gt", "threshold": threshold, "duration_s": durationS, "severity": "warning"}
	}
	state := func(kind string, durationS int) obj {
		return obj{"metric": kind, "duration_s": durationS, "severity": "warning"}
	}
	with := func(body obj, name string, value any) obj {
		body[name] = value
		return body
	}
	for name, c := range map[string]struct {
		body   obj
		fields obj // nil when the rule is fine
	}{
		"lowest percentage":        {metric("cpu", 1, 60), nil},
		"highest percentage":       {metric("disk", 100, 3600), nil},
		"highest temperature":      {metric("temp", 120, 60), nil},
		"shortest silence":         {state("agent_offline", 90), nil},
		"longest silence":          {state("agent_offline", 3600), nil},
		"shortest stop":            {state("service_down", 10), nil},
		"longest stop":             {state("service_down", 3600), nil},
		"percentage too low":       {metric("mem", 0.9, 60), obj{"threshold": percent}},
		"percentage too high":      {metric("mem", 101, 60), obj{"threshold": percent}},
		"temperature too high":     {metric("temp", 121, 60), obj{"threshold": celsius}},
		"metric too short":         {metric("cpu", 90, 59), obj{"duration_s": metricTime}},
		"metric too long":          {metric("cpu", 90, 3601), obj{"duration_s": metricTime}},
		"silence too short":        {state("agent_offline", 89), obj{"duration_s": "Süre 90-3600 saniye arasında olmalı."}},
		"silence too long":         {state("agent_offline", 3601), obj{"duration_s": "Süre 90-3600 saniye arasında olmalı."}},
		"stop too short":           {state("service_down", 9), obj{"duration_s": "Süre 10-3600 saniye arasında olmalı."}},
		"stop too long":            {state("service_down", 3601), obj{"duration_s": "Süre 10-3600 saniye arasında olmalı."}},
		"no threshold":             {metric("cpu", nil, 60), obj{"threshold": invalid}},
		"no operator":              {with(metric("cpu", 90, 60), "operator", nil), obj{"operator": invalid}},
		"unknown operator":         {with(metric("cpu", 90, 60), "operator", "eq"), obj{"operator": invalid}},
		"unknown severity":         {with(metric("cpu", 90, 60), "severity", "info"), obj{"severity": invalid}},
		"unknown metric":           {metric("load", 90, 60), obj{"metric": invalid}},
		"empty":                    {obj{}, obj{"metric": invalid, "severity": invalid}},
		"threshold without metric": {with(state("agent_offline", 90), "threshold", 5), obj{"threshold": invalid}},
		"operator without metric":  {with(state("service_down", 10), "operator", "gt"), obj{"operator": invalid}},
		"metric of a service":      {with(metric("cpu", 90, 60), "service_id", foreign), obj{"service_id": invalid}},
		"silence of a service":     {with(state("agent_offline", 90), "service_id", foreign), obj{"service_id": invalid}},
		"service of another server": {with(state("service_down", 10), "service_id", foreign),
			obj{"service_id": invalid}},
		"unknown service": {with(state("service_down", 10), "service_id", uuid.NewString()), obj{"service_id": invalid}},
	} {
		t.Run(name, func(t *testing.T) {
			r := e.do("POST", path, owner.access, c.body)
			r.t = t
			if c.fields == nil {
				r.want(201)
			} else if got := r.fields(); !reflect.DeepEqual(got, c.fields) {
				t.Errorf("fields = %v, want %v", got, c.fields)
			}
		})
	}

	// A patch has the same limits, those of the rule's kind.
	for kind, patches := range map[string][]obj{
		"cpu":           {{"threshold": 101}, {"threshold": 0}, {"duration_s": 59}, {"operator": "eq"}, {"severity": "info"}},
		"temp":          {{"threshold": 121}},
		"agent_offline": {{"duration_s": 89}, {"threshold": 5}, {"operator": "gt"}},
		"service_down":  {{"duration_s": 9}},
	} {
		var rule string
		e.query(&rule, `SELECT id::text FROM alert_rules WHERE server_id = $1 AND metric = $2 ORDER BY created_at, id LIMIT 1`, id, kind)
		for _, patch := range patches {
			for field := range patch {
				e.do("PATCH", "/api/v1/alert-rules/"+rule, owner.access, patch).wantField(field)
			}
		}
	}
	for _, body := range []any{nil, "text", obj{"metric": 5}, obj{"service_id": "nope"}, obj{"threshold": "90"}} {
		e.do("POST", path, owner.access, body).wantError(400, "bad_request")
	}
	e.do("PATCH", "/api/v1/alert-rules/nope", owner.access, obj{}).wantError(400, "bad_request")
}
