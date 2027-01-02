package fount_api

import sdl "vendor:sdl3"
import app "data"
import pipeline "fount:fount_sdl/pipeline/data"

Graphics :: app.Graphics
Hooks :: app.Hooks
Frame :: app.Frame
Shader :: pipeline.Shader
Pipeline :: pipeline.Pipeline
Handle :: pipeline.Handle

Texture :: ^sdl.GPUTexture
Sampler :: ^sdl.GPUSampler
Texture_Binding :: sdl.GPUTextureSamplerBinding
Texture_Format :: sdl.GPUTextureFormat
Blend_State :: sdl.GPUColorTargetBlendState
