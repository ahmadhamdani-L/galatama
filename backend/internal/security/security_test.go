package security

import (
	"math"
	"testing"
)

func TestValidatePlayerMovement_LegalAndClamped(t *testing.T) {
	// 1. Legal step along North bank walkway (Z = -15.0)
	res, err := ValidatePlayerMovement(-10.0, -15.0, -9.75, 0.0, -15.0, 0.5, 0.066, 0.066)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if res.Corrected || res.SpeedAnomaly {
		t.Fatalf("expected legal movement without correction, got %+v", res)
	}

	// 2. Speed-hack teleport attempt (20m in 66ms) -> clamped & flagged as SpeedAnomaly
	res2, err := ValidatePlayerMovement(-10.0, -15.0, 10.0, 0.0, -15.0, 0.0, 0.066, 0.066)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if !res2.Corrected || !res2.SpeedAnomaly {
		t.Fatalf("expected teleport to be clamped and marked SpeedAnomaly, got %+v", res2)
	}
	if res2.X >= -8.0 {
		t.Fatalf("clamped X moved too far: %f", res2.X)
	}

	// 3. Attempting to step into pond water (Z = -12.1 inside water margin 12.6) -> pushed onto dry bank
	res3, err := ValidatePlayerMovement(0.0, -12.8, 0.0, 0.0, -12.2, 0.0, 0.1, 0.1)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if !res3.Corrected || !res3.BoundsClamped || res3.Z > -(WaterHalfZ+WaterMargin)+0.001 {
		t.Fatalf("expected pond water exclusion clamp, got %+v", res3)
	}

	// 4. Reject NaN / Inf coordinates
	if _, err := ValidatePlayerMovement(0, -15, math.NaN(), 0, -15, 0, 0.066, 0.066); err == nil {
		t.Fatalf("expected NaN coordinate rejection")
	}
}

func TestValidateClientVersion(t *testing.T) {
	if err := ValidateClientVersion("0.1.0"); err != nil {
		t.Fatalf("expected 0.1.0 valid: %v", err)
	}
	if err := ValidateClientVersion("1.2.3"); err != nil {
		t.Fatalf("expected 1.2.3 valid: %v", err)
	}
	if err := ValidateClientVersion("0.0.9"); err == nil {
		t.Fatalf("expected 0.0.9 rejected")
	}
}

func TestTokenBucket(t *testing.T) {
	tb := NewTokenBucket(3, 1)
	for i := 0; i < 3; i++ {
		if !tb.Allow(1) {
			t.Fatalf("expected token %d allowed", i)
		}
	}
	if tb.Allow(1) {
		t.Fatalf("expected 4th immediate request rate-limited")
	}
}
