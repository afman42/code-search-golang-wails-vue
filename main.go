package main

import (
	"context"
	"embed"
	"fmt"
	"os"

	"github.com/wailsapp/wails/v3/pkg/application"
)

//go:embed all:frontend/dist
var assets embed.FS

func (a *App) ServiceStartup(ctx context.Context, _ application.ServiceOptions) error {
	a.startup(ctx)
	return nil
}

func (a *App) ServiceShutdown() error {
	a.shutdown(a.getCtx())
	return nil
}

func main() {
	service := NewApp()
	InitializePollingLogManager()
	if manager := GetPollingManager(); manager != nil {
		manager.StartLogTailing()
	}

	app := application.New(application.Options{
		Name:     "code-search-golang",
		Services: []application.Service{application.NewService(service)},
		Assets:   application.AssetOptions{Handler: application.AssetFileServerFS(assets)},
		Mac:      application.MacOptions{ApplicationShouldTerminateAfterLastWindowClosed: true},
	})
	app.Window.NewWithOptions(application.WebviewWindowOptions{
		Title: "code-search-golang",
		Width: 1024, Height: 768,
		MinWidth: 800, MinHeight: 600,
		BackgroundColour: application.NewRGB(255, 255, 255),
		URL:              "/",
	})
	if err := app.Run(); err != nil {
		fmt.Fprintf(os.Stderr, "Error running application: %v\n", err)
		os.Exit(1)
	}
}
