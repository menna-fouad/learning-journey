# getting command arguments

if {$argc < 2} {
    puts "Usage: tclsh scripts/synth.tcl <top> <drill_dir> \[period\]"
    puts "Vivado: vivado -mode batch -nojournal -nolog \
    -source scripts/synth.tcl -tclargs <top> <drill_dir> \[period\]"
    exit 1
}

set top [lindex $argv 0]
set drill_dir [lindex $argv 1]
set part xc7a100tcsg324-1

if {$argc > 2} {
    set period [lindex $argv 2]
} else {
    set period 10.0
}

# Getting source files, and creating output (results) file

set root [file normalize $drill_dir] ;# file path format: <repo>/drills/<name>
set repo_root [file dirname [file dirname $root]]
set name [file tail $root]

set rtl_dir [file join $root rtl]
set rtl_dir [file join $root rtl]
set common_rtl_dir [file join $repo_root common rtl]

set local_srcs [lsort [glob -nocomplain -directory $rtl_dir *.{sv,v}]]
set common_srcs [lsort [glob -nocomplain -directory $common_rtl_dir *.{sv,v}]]

set srcs [concat $local_srcs $common_srcs]

if {[llength $srcs] == 0} {
    puts "No RTL Found in $rtl_dir"
    exit 1
}

if {$name eq "06-systolic-os"} {
    lappend srcs [file join $repo_root drills 05-mac-pe rtl mac_pe_d.sv]
}

set output_dir [file join $repo_root reports $name $top]
file mkdir $output_dir

puts "top=$top name=$name period=$period"
puts "repo_root=$repo_root"
puts "output_dir=$output_dir"
foreach src $srcs {
    puts "src=$src"
}

# Saving source files to memory in Vivado, synthesizing design, and obtaining reports

read_verilog -sv $srcs

set generic_params [lrange $argv 3 end]
set synth_args [list -top $top -part $part -mode out_of_context]

foreach param $generic_params {
    lappend synth_args -generic $param
}

synth_design {*}$synth_args

create_clock -period $period -name clk [get_ports clk]
report_utilization -file [file join $output_dir utilization.rpt]
report_timing_summary -file [file join $output_dir timing.rpt]

set types {}
foreach cell [get_cells -hierarchical] {
    lappend types [get_property REF_NAME $cell]
}
set types [lsort -unique $types]

foreach type $types {
    set cells [get_cells -hierarchical -filter "REF_NAME == $type"]
    puts "$type: [llength $cells]"
}

set fh [open [file join $output_dir utilization.rpt] r]
set util [read $fh]
close $fh

proc extract_util {report resource {optional 0}} {
    foreach line [split $report "\n"] {
        set cols [split $line "|"]
        if {[llength $cols] >= 3} {
            set label [string trim [lindex $cols 1] " *"]

            if {$label eq $resource} {
                return [string trim [lindex $cols 2] " *"]
            }
        }
    }

    if {$optional} {
        return 0
    }

    error "Resource '$resource' not found in utilization report"
}

set ffs [extract_util $util "Register as Flip Flop"]
set luts [extract_util $util "Slice LUTs"]
set lut_logic [extract_util $util "LUT as Logic"]
set lut_mem [extract_util $util "LUT as Memory"]
set lut_ram [extract_util $util "LUT as Distributed RAM" 1]
set dsps [extract_util $util "DSPs"]
set brams [extract_util $util "Block RAM Tile"]

set paths [get_timing_paths -setup -from [all_registers] -to [all_registers] -max_paths 50]
if {[llength $paths] > 0} {
    set slack [get_property SLACK [lindex $paths 0]]
    set fmax [format %.1f [expr {1000.0 / ($period - $slack)}]]
} else {
    set slack "n/a"
    set fmax "n/a"
}

puts "Slack: $slack"
puts "F_max: $fmax"

# Writing summary.txt

set summary [open [file join $output_dir summary.txt] w]
puts $summary "drill=$name"
puts $summary "top=$top"
puts $summary "period=$period"
puts $summary "part = $part\n"

puts $summary "FF=$ffs"
puts $summary "LUT=$luts"
puts $summary "LUT_LOGIC=$lut_logic"
puts $summary "LUT_MEMORY=$lut_mem"
puts $summary "LUT_RAM=$lut_ram"
puts $summary "DSP=$dsps"
puts $summary "BRAM=$brams\n"

puts $summary "slack=$slack"
puts $summary "F_max=$fmax"

close $summary
