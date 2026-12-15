package main

import (
	"testing"

	"github.com/wailsapp/wails/v3/pkg/application"
)

func TestWailsServiceLifecycle(t *testing.T) {
	var service interface {
		application.ServiceStartup
		application.ServiceShutdown
	} = &App{}
	if err := service.ServiceStartup(t.Context(), application.ServiceOptions{}); err != nil {
		t.Fatal(err)
	}
	if !service.(*App).IsAppReady() {
		t.Fatal("frontend readiness poll failed after startup")
	}
	if err := service.ServiceShutdown(); err != nil {
		t.Fatal(err)
	}
}
