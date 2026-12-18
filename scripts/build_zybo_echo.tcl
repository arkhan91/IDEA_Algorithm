set repository_root [file normalize [file join [file dirname [info script]] ..]]
set project_directory [file join $repository_root build vivado_zybo_echo]

if {[file exists $project_directory]} {
  file delete -force $project_directory
}

create_project idea_zybo_echo $project_directory -part xc7z010clg400-1

set source_files {
  uart.sv
  idea_echo_zybo_top.sv
}

foreach source_file $source_files {
  add_files -norecurse \
      [file join $repository_root src systemverilog $source_file]
}

add_files -fileset constrs_1 -norecurse \
    [file join $repository_root constraints zybo_idea.xdc]

set_property top idea_echo_zybo_top [get_filesets sources_1]
set_property target_language Verilog [current_project]
update_compile_order -fileset sources_1

launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1

set run_status [get_property STATUS [get_runs impl_1]]
if {[string first "ERROR" $run_status] >= 0} {
  error "Vivado implementation failed: $run_status"
}

set bitstream_path [file join $project_directory idea_zybo_echo.runs impl_1 \
    idea_echo_zybo_top.bit]
puts "Bitstream: $bitstream_path"
