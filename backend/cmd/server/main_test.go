package main

import (
	"strings"
	"testing"
)

func TestProductionSecret(t *testing.T) {
	for _, s := range []string{"", "short", "change-this-256bit-production-secret", "galatama-dev-jwt-secret-change-in-production", "CHANGE_ME_AT_LEAST_32_BYTES_NEVER_USE_IN_PRODUCTION", strings.Repeat(" ", 40)} {
		if validProductionSecret(s) {
			t.Error("placeholder secret accepted")
		}
	}
	if !validProductionSecret("unit-test-fixture-with-32-or-more-characters") {
		t.Error("valid format rejected")
	}
}

func TestProductionConfig(t *testing.T) {
	for _, db := range []string{"", "postgres://galatama:galatama_dev_password@postgres/galatama", "postgres://gala:CHANGE_ME@postgres"} {
		if validProductionDatabase(db) {
			t.Fatal("example credentials accepted")
		}
	}
	const unit = "ca-app-pub-1234/"
	valid := unit + "1," + unit + "2," + unit + "3," + unit + "4," + unit + "5"
	if !validRewardedUnits(valid) {
		t.Error("valid placement list rejected")
	}
	for _, bad := range []string{",,,,", valid + ",", strings.Replace(valid, "/5", "/4", 1), strings.Replace(valid, "1234", "3940256099942544", 1)} {
		if validRewardedUnits(bad) {
			t.Error("invalid placement list accepted")
		}
	}
}
