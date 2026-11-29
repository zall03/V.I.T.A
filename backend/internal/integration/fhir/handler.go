package fhir

import (
	"backend/internal/platform"
	"backend/internal/users"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
)

type Handler struct {
	Service *Service
}

func (h Handler) Routes(g *gin.RouterGroup) {
	g.GET("/encounters/:id/fhir/status", h.Status)
	g.GET("/encounters/:id/fhir/resources", h.Resources)
	g.POST("/encounters/:id/fhir/prepare", h.Prepare)
	g.POST("/encounters/:id/fhir/submit", h.Submit)
	g.POST("/encounters/:id/fhir/retry", h.Retry)
}

func (h Handler) Status(c *gin.Context) {
	id, err := uuid.Parse(c.Param("id"))
	if err != nil {
		platform.Fail(c, platform.Invalid)
		return
	}
	v, err := h.Service.Status(c.Request.Context(), users.Current(c), id)
	platform.Respond(c, 200, v, err)
}

func (h Handler) Resources(c *gin.Context) {
	id, err := uuid.Parse(c.Param("id"))
	if err != nil {
		platform.Fail(c, platform.Invalid)
		return
	}
	v, err := h.Service.Resources(c.Request.Context(), users.Current(c), id)
	platform.Respond(c, 200, v, err)
}

func (h Handler) Prepare(c *gin.Context) {
	id, err := uuid.Parse(c.Param("id"))
	if err != nil {
		platform.Fail(c, platform.Invalid)
		return
	}
	v, err := h.Service.Prepare(c.Request.Context(), users.Current(c), id)
	platform.Respond(c, 201, v, err)
}

func (h Handler) Submit(c *gin.Context) {
	id, err := uuid.Parse(c.Param("id"))
	if err != nil {
		platform.Fail(c, platform.Invalid)
		return
	}
	v, err := h.Service.Submit(c.Request.Context(), users.Current(c), id, false)
	platform.Respond(c, 200, v, err)
}

func (h Handler) Retry(c *gin.Context) {
	id, err := uuid.Parse(c.Param("id"))
	if err != nil {
		platform.Fail(c, platform.Invalid)
		return
	}
	v, err := h.Service.Submit(c.Request.Context(), users.Current(c), id, true)
	platform.Respond(c, 200, v, err)
}
