# visualize.jl
# Generates an SVG figure of the used shipping services from the final solution.
# Call: generate_solution_svg(master_result, active_columns, data; path="solution.svg")

# Real Mediterranean coordinates (lon, lat) for known ports
const PORT_COORDS = Dict(
    "ALG" => (-5.45,  36.13),  # Algeciras
    "VAL" => (-0.32,  39.45),  # Valencia
    "BAR" => (2.17,   41.38),  # Barcelona
    "MRS" => (5.35,   43.30),  # Marseille-Fos
    "GEN" => (8.92,   44.41),  # Genoa
    "GIO" => (15.90,  38.42),  # Gioia Tauro
    "PIR" => (23.62,  37.94),  # Piraeus
    "PSD" => (32.57,  31.26),  # Port Said
)

# One distinct color per service (cycles if more than 8 services)
const SERVICE_COLORS = [
    "#e41a1c", "#377eb8", "#4daf4a", "#984ea3",
    "#ff7f00", "#a65628", "#f781bf", "#999999",
]

function _project(lon, lat, lon_min, lon_max, lat_min, lat_max, width, height, margin)
    x = margin + (lon - lon_min) / (lon_max - lon_min) * (width - 2margin)
    # SVG y-axis is flipped
    y = margin + (lat_max - lat) / (lat_max - lat_min) * (height - 2margin)
    return x, y
end

"""
    generate_solution_svg(master_result, active_columns, data;
                          path="solution.svg", width=800, height=500, margin=60)

Write an SVG file showing the active shipping services in the final solution.
Each service gets a distinct color. Arcs are drawn as curved arrows with the
arc cost annotated. Ports are drawn as labeled circles.
"""
function generate_solution_svg(master_result, active_columns, data;
                                path::String="",
                                width::Int=800, height::Int=500, margin::Int=30)
    path = isempty(path) ? data.instance_name * "_solution.svg" : path

    # Collect used services (same logic as print_used_services)
    used = []
    for (i, col) in enumerate(active_columns)
        if haskey(master_result.y, i) && master_result.y[i] > 1e-6
            push!(used, (idx=i, col=col))
        end
    end

    if isempty(used)
        println("No active services found — SVG not generated.")
        return
    end

    # Determine coordinate bounds from ports that appear in the solution
    all_ports = union([Set([a[1], a[2]] for a in u.col.arcs) for u in used]...)
    all_ports = union(all_ports...)

    coords = Dict{String,Tuple{Float64,Float64}}()
    for p in data.N
        if haskey(PORT_COORDS, p)
            coords[p] = PORT_COORDS[p]
        else
            # Fallback: place unknown ports at origin (should not happen for med instances)
            @warn "No coordinates for port $p — placing at (0,0)"
            coords[p] = (0.0, 0.0)
        end
    end

    lons = [v[1] for v in values(coords)]
    lats = [v[2] for v in values(coords)]
    lon_min, lon_max = minimum(lons) - 1.5, maximum(lons) + 1.5
    lat_min, lat_max = minimum(lats) - 1.5, maximum(lats) + 1.5

    proj(lon, lat) = _project(lon, lat, lon_min, lon_max, lat_min, lat_max, width, height, margin)

    io = IOBuffer()

    # SVG header
    println(io, """<svg xmlns="http://www.w3.org/2000/svg" width="$width" height="$height" font-family="sans-serif">""")

    # Background
    println(io, """  <rect width="$width" height="$height" fill="#eef4fa"/>""")

    # Arrow marker defs — one per color
    println(io, "  <defs>")
    for (ci, color) in enumerate(SERVICE_COLORS)
        safe = replace(color, "#" => "")
        println(io, """    <marker id="arrow_$safe" markerWidth="8" markerHeight="8" refX="6" refY="3" orient="auto">
      <path d="M0,0 L0,6 L8,3 z" fill="$color"/>
    </marker>""")
    end
    println(io, "  </defs>")

    # Draw arcs for each used service
    for (si, u) in enumerate(used)
        color = SERVICE_COLORS[mod1(si, length(SERVICE_COLORS))]
        safe  = replace(color, "#" => "")
        col   = u.col

        for arc in col.arcs
            p1, p2 = arc
            x1, y1 = proj(coords[p1]...)
            x2, y2 = proj(coords[p2]...)

            # Slight quadratic curve offset to separate bidirectional arcs
            mx, my = (x1 + x2) / 2, (y1 + y2) / 2
            dx, dy = x2 - x1, y2 - y1
            # Perpendicular offset for arc curve
            len = sqrt(dx^2 + dy^2)
            nx, ny = len > 0 ? (-dy / len, dx / len) : (0.0, 0.0)
            ox, oy = nx * 18, ny * 18
            cx, cy = mx + ox, my + oy

            arc_cost = get(data.arc_cost_usd, (p1, p2, col.vessel_class), 0.0)
            cost_str = "\$$(round(Int, arc_cost/1000))k"

            println(io, """  <path d="M $x1 $y1 Q $cx $cy $x2 $y2"
    fill="none" stroke="$color" stroke-width="2.2" opacity="0.85"
    marker-end="url(#arrow_$safe)"/>""")

            # Label parallel to the arc, offset perpendicular so it doesn't overlap
            angle_deg = atan(dy, dx) * 180 / π
            # Flip angle if text would be upside-down (going left)
            if angle_deg > 90 || angle_deg < -90
                angle_deg += 180
            end
            angle_deg = round(angle_deg, digits=1)
            lx = round(cx + nx * 16, digits=1)
            ly = round(cy + ny * 16, digits=1)
            println(io, """  <text x="$lx" y="$ly" font-size="18" font-weight="bold" fill="$color" text-anchor="middle"
    transform="rotate($angle_deg $lx $ly)"
    style="paint-order:stroke; stroke:white; stroke-width:4px; stroke-linejoin:round;">$cost_str</text>""")
        end
    end

    # Draw port circles and labels
    for p in data.N
        x, y = proj(coords[p]...)
        println(io, """  <circle cx="$x" cy="$y" r="7" fill="white" stroke="#333" stroke-width="1.5"/>""")
        println(io, """  <text x="$x" y="$(y-13)" font-size="14" font-weight="bold" fill="#222" text-anchor="middle">$p</text>""")
    end

    # Legend
    row_h = 26
    legend_x = width - margin - 190
    legend_y = margin
    println(io, """  <rect x="$legend_x" y="$legend_y" width="185" height="$(28 + length(used)*row_h)" rx="5" fill="white" stroke="#aaa" stroke-width="1" opacity="0.9"/>""")
    println(io, """  <text x="$(legend_x+8)" y="$(legend_y+18)" font-size="16" font-weight="bold" fill="#222">Active Services</text>""")
    for (si, u) in enumerate(used)
        color = SERVICE_COLORS[mod1(si, length(SERVICE_COLORS))]
        col   = u.col
        ly    = legend_y + 22 + si * row_h
        cost_k = round(Int, col.operating_cost / 1000)
        label = "$(col.vessel_class): \$$(cost_k)k"
        println(io, """  <rect x="$(legend_x+8)" y="$(ly-13)" width="16" height="13" fill="$color" rx="2"/>""")
        println(io, """  <text x="$(legend_x+30)" y="$ly" font-size="15" fill="#222">$label</text>""")
    end

    println(io, "</svg>")

    svg_str = String(take!(io))
    open(path, "w") do f
        write(f, svg_str)
    end
    println("SVG written to: $path")
end

"""
    save_results(stats; csv_path="results.csv", typ_path="results_table.typ")

Append one row of run statistics to a CSV file and regenerate a Typst table snippet.

`stats` should be a NamedTuple with fields:
  instance, init_cols, final_cols, cg_iters, lp_obj, ip_obj, runtime_s
"""
function save_results(stats; csv_path::String="results.csv", typ_path::String="results_table.typ")
    # --- CSV ---
    write_header = !isfile(csv_path)
    open(csv_path, "a") do f
        if write_header
            println(f, "instance,init_cols,final_cols,cg_iters,lp_obj,ip_obj,runtime_s")
        end
        println(f, join([
            stats.instance,
            stats.init_cols,
            stats.final_cols,
            stats.cg_iters,
            round(stats.lp_obj; digits=2),
            round(stats.ip_obj; digits=2),
            round(stats.runtime_s; digits=1),
        ], ","))
    end
    println("Results appended to: $csv_path")

    # --- Rebuild Typst table from full CSV ---
    rows = readlines(csv_path)
    header = rows[1]
    data_rows = rows[2:end]

    io = IOBuffer()
    println(io, "// Auto-generated by save_results() — do not edit manually")
    println(io, "#align(center)[")
    println(io, "  #table(")
    println(io, "    columns: (auto, auto, auto, auto, auto, auto, auto),")
    println(io, "    stroke: 0.5pt,")
    println(io, "    align: center,")
    println(io, "    table.header(")
    println(io, "      [*Instance*], [*Init. cols*], [*Final cols*], [*CG iters*],")
    println(io, "      [*LP obj (\\\$)*], [*IP obj (\\\$)*], [*Time (s)*],")
    println(io, "    ),")
    for row in data_rows
        isempty(strip(row)) && continue
        fields = split(row, ",")
        # fields: instance, init_cols, final_cols, cg_iters, lp_obj, ip_obj, runtime_s
        formatted = [strip(f) for f in fields]
        for idx in [5, 6]  # lp_obj and ip_obj columns
            if length(formatted) >= idx
                formatted[idx] = "\\\$" * formatted[idx]
            end
        end
        cells = join(["[$f]" for f in formatted], ", ")
        println(io, "    $cells,")
    end
    println(io, "  )")
    println(io, "]")

    open(typ_path, "w") do f
        write(f, String(take!(io)))
    end
    println("Typst table written to: $typ_path")
end
