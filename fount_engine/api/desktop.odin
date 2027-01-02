#+build !freestanding
package fount_api

import engine "fount:fount_engine"
import pipeline "fount:fount_sdl/pipeline"
import buffers "fount:fount_sdl/buffers"
import targets "fount:fount_sdl/targets"

run :: engine.run
run_raw :: engine.run_app
create_pipelines_raw :: pipeline.create_pipelines
release_raw :: pipeline.release

create_storage :: buffers.create
map_storage :: buffers.map_write
end_uploads :: buffers.end_uploads
record_bytes :: buffers.record_bytes
record_delta :: buffers.record_delta
upload_stream :: buffers.upload
upload_bytes :: buffers.upload_bytes
release_stream :: buffers.release
upload_ranges :: buffers.upload_delta

create_images :: targets.create
release_images :: targets.release
