# Generate an UpdateMEM MMI for the processorless 32-bit AXI BRAM used by
# soc_4core_trial. Vivado's write_mem_info does not emit an MMI for a custom
# processor connected through AXI, so this follows the AMD AR 63041 workaround.
#
# Usage (with the implemented design open):
#   source scripts/write_mmi_processorless_vcu129.tcl
#   write_mmi_processorless mem_bram path/to/output.mmi

proc write_mmi_processorless {cell_pattern filename} {
    set lanes {}

    foreach cell [get_cells -hierarchical -filter {REF_NAME == RAMB36E2}] {
        set metadata [get_property BMM_INFO_MEMORY_DEVICE $cell]
        if {$metadata eq "" || ![string match "*$cell_pattern*" $cell]} {
            continue
        }

        if {![regexp {\[([0-9]+):([0-9]+)\]\[([0-9]+):([0-9]+)\]} \
                  $metadata -> msb lsb addr_begin addr_end]} {
            error "Unsupported BMM_INFO_MEMORY_DEVICE '$metadata' on $cell"
        }

        set loc [get_property LOC $cell]
        if {![regsub {^RAMB36_} $loc {} placement]} {
            error "Unexpected RAMB36E2 placement '$loc' on $cell"
        }

        lappend lanes [list $msb $lsb $addr_begin $addr_end $placement $cell]
    }

    if {[llength $lanes] != 16} {
        error "Expected 16 RAMB36E2 lanes matching '$cell_pattern', found [llength $lanes]"
    }

    # BMG implements this 32-bit memory as sixteen 2-bit lanes. This is the
    # lane order used by the AR 63041 script for a 16-RAMB36 organization.
    set lane_order {7 5 3 1 15 13 11 9 23 21 19 17 31 29 27 25}
    set ordered_lanes {}
    foreach wanted_msb $lane_order {
        set found {}
        foreach lane $lanes {
            if {[lindex $lane 0] == $wanted_msb} {
                set found $lane
                break
            }
        }
        if {$found eq ""} {
            error "Missing RAMB36E2 lane with MSB $wanted_msb"
        }
        lappend ordered_lanes $found
    }

    set first_lane [lindex $ordered_lanes 0]
    set word_begin [lindex $first_lane 2]
    set word_end   [lindex $first_lane 3]
    set byte_begin [expr {$word_begin * 4}]
    set byte_end   [expr {(($word_end + 1) * 4) - 1}]

    set fileout [open $filename w]
    puts $fileout {<?xml version="1.0" encoding="UTF-8"?>}
    puts $fileout {<MemInfo Version="1" Minor="0">}
    puts $fileout {  <Processor Endianness="Little" InstPath="dummy">}
    puts $fileout "    <AddressSpace Name=\"mem_bram\" Begin=\"$byte_begin\" End=\"$byte_end\">"
    puts $fileout {      <BusBlock>}

    foreach lane $ordered_lanes {
        lassign $lane msb lsb addr_begin addr_end placement cell
        puts $fileout "        <BitLane MemType=\"RAMB32\" Placement=\"$placement\">"
        puts $fileout "          <DataWidth MSB=\"$msb\" LSB=\"$lsb\"/>"
        puts $fileout "          <AddressRange Begin=\"$addr_begin\" End=\"$addr_end\"/>"
        puts $fileout {          <Parity ON="false" NumBits="0"/>}
        puts $fileout {        </BitLane>}
    }

    puts $fileout {      </BusBlock>}
    puts $fileout {    </AddressSpace>}
    puts $fileout {  </Processor>}
    puts $fileout {  <Config>}
    puts $fileout "    <Option Name=\"Part\" Val=\"[get_property PART [current_project]]\"/>"
    puts $fileout {  </Config>}
    puts $fileout {</MemInfo>}
    close $fileout

    puts "MMI file created: $filename"
    puts [format "Mapped byte range: 0x%08X-0x%08X" $byte_begin $byte_end]
    return $filename
}
