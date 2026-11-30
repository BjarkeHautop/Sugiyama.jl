# Phase 2: insert dummy vertices for edges spanning more than one rank, then
# reorder vertices within each rank to reduce edge crossings.
#
# Crossing minimization uses the classic median/barycenter bilayer-sweep
# heuristic (Sugiyama, Tagawa & Toda 1981 / Gansner et al. 1993): repeatedly
# sweep down then up through the ranks, reordering each rank by the
# median/average position of its already-fixed neighbors in the previous
# sweep direction, optionally followed by a greedy pairwise `transpose` pass
# that swaps adjacent vertices whenever doing so reduces the local crossing
# count. We keep the best ordering found and stop once a few sweeps in a row
# fail to improve on it (finding the true minimum is NP-hard).

function insert_dummy_vertices!(g::SugiGraph, dummy_width::Float64)
    for eid in [eid for eid in eachindex(g.edges) if g.edges[eid] !== nothing]
        e = g.edges[eid]
        # Split every edge spanning more than one rank
        g.verts[e.head].rank - g.verts[e.tail].rank <= 1 && continue
        tail, head = e.tail, e.head
        origin = g.origin[eid]
        _rem_edge!(g, eid)
        t = tail
        for r = (g.verts[tail].rank+1):(g.verts[head].rank-1)
            d = _add_vertex!(g; width = dummy_width, height = 0.0, is_dummy = true)
            g.verts[d].rank = r
            _add_edge!(g, t, d; origin)
            t = d
        end
        _add_edge!(g, t, head; origin)
    end
end

"""The single neighbor in `nbrs` other than `prev`."""
function _next_on_chain(nbrs::Vector{Int}, prev::Int)
    return only(w for w in nbrs if w != prev)
end

"""
    extract_edge_paths(g, tails, heads) -> Vector{Vector{Int}}

For each input edge `oid` (originally running from local vertex `tails[oid]`
to `heads[oid]`, before cycle removal or dummy insertion touched it), return
the ordered chain of vertex ids it was split into: endpoints plus any dummy
vertices inserted to route it across ranks. Must be called after
`insert_dummy_vertices!`, and relies on `g.origin` still identifying, for
every edge currently in `g`, which of the `1:length(tails)` input edges it
descends from (true as long as `tails`/`heads` were captured before any
mutation of a freshly built graph, whose edges are self-origin by
construction).
"""
function extract_edge_paths(g::SugiGraph, tails::Vector{Int}, heads::Vector{Int})
    m = length(tails)
    by_origin = [Int[] for _ = 1:m]
    for eid in eachindex(g.edges)
        e = g.edges[eid]
        e === nothing && continue
        push!(by_origin[g.origin[eid]], eid)
    end

    paths = Vector{Vector{Int}}(undef, m)
    for oid = 1:m
        adj = Dict{Int,Vector{Int}}()
        for eid in by_origin[oid]
            e = g.edges[eid]
            push!(get!(() -> Int[], adj, e.tail), e.head)
            push!(get!(() -> Int[], adj, e.head), e.tail)
        end
        chain = Int[tails[oid]]
        prev, cur = 0, tails[oid]
        while cur != heads[oid]
            nxt = _next_on_chain(adj[cur], prev)
            push!(chain, nxt)
            prev, cur = cur, nxt
        end
        paths[oid] = chain
    end
    return paths
end

# ---- vertex ordering within ranks --------------------------------------

mutable struct SugiOrder
    layers::Vector{Vector{Int}}
    positions::Vector{Int}     # position within layer, indexed by vertex id
end

function SugiOrder(layers::Vector{Vector{Int}}, n::Int)
    positions = zeros(Int, n)
    for layer in layers, (p, v) in enumerate(layer)
        positions[v] = p
    end
    return SugiOrder(layers, positions)
end

Base.copy(o::SugiOrder) = SugiOrder([copy(l) for l in o.layers], copy(o.positions))

function _init_order_dfs!(
    g::SugiGraph,
    v::Int,
    visited::BitVector,
    layers::Vector{Vector{Int}},
)
    visited[v] && return
    visited[v] = true
    push!(layers[g.verts[v].rank], v)
    for w in collect(out_neighbors(g, v))
        _init_order_dfs!(g, w, visited, layers)
    end
    return
end

function init_order(g::SugiGraph)
    n = _nv(g)
    n == 0 && return SugiOrder(Vector{Int}[], 0)
    max_rank = maximum(v.rank for v in g.verts)
    layers = [Int[] for _ = 1:max_rank]
    visited = falses(n)
    for v = 1:n
        _init_order_dfs!(g, v, visited, layers)
    end
    return SugiOrder(layers, n)
end

function exchange!(order::SugiOrder, r::Int, i::Int, j::Int)
    layer = order.layers[r]
    order.positions[layer[i]], order.positions[layer[j]] = j, i
    layer[i], layer[j] = layer[j], layer[i]
    return order
end

function barycenter(g::SugiGraph, v::Int, move_down::Bool, positions::Vector{Int})
    neighbors = collect(move_down ? in_neighbors(g, v) : out_neighbors(g, v))
    isempty(neighbors) && return Float64(positions[v])
    return sum(positions[n] for n in neighbors) / length(neighbors)
end

function median(g::SugiGraph, v::Int, move_down::Bool, positions::Vector{Int})
    neighbors = move_down ? in_neighbors(g, v) : out_neighbors(g, v)
    adj = sort!([
        positions[n] for n in neighbors if abs(g.verts[v].rank - g.verts[n].rank) == 1
    ])
    p = length(adj)
    p == 0 && return Inf
    m = p ÷ 2
    if isodd(p)
        return Float64(adj[m+1])
    elseif p == 2
        return (adj[1] + adj[2]) / 2.0
    else
        left = adj[m] - adj[1]
        right = adj[p] - adj[m+1]
        return (adj[m] * right + adj[m+1] * left) / (left + right)
    end
end

function order_layer(g::SugiGraph, move_down::Bool, cur::SugiOrder, cm::F) where {F}
    nlayers = length(cur.layers)
    new_layers = [copy(l) for l in cur.layers]
    positions = copy(cur.positions)
    ranks = move_down ? (2:nlayers) : (nlayers-1):-1:1

    for r in ranks
        layer = new_layers[r]
        scores = Dict(v => cm(g, v, move_down, positions) for v in layer)
        sort!(layer; by = v -> scores[v])
        for (p, v) in enumerate(layer)
            positions[v] = p
        end
    end
    return SugiOrder(new_layers, positions)
end

function bilayer_cross_count(g::SugiGraph, order::SugiOrder, rank::Int)
    north = order.layers[rank]
    south = order.layers[rank+1]
    # Edges sharing a north vertex never cross, so each vertex's endpoints are
    # sorted; otherwise `count_crossings` would count them as inversions.
    endpoints = Int[]
    for v in north
        first = length(endpoints) + 1
        for n in out_neighbors(g, v)
            abs(g.verts[v].rank - g.verts[n].rank) == 1 || continue
            push!(endpoints, order.positions[n])
        end
        sort!(view(endpoints, first:length(endpoints)))
    end
    return count_crossings(endpoints, length(south))
end

"""Count inversions of `endpoints` (positions in `1:south_len`) using a
Fenwick tree; equivalent to (but simpler than) the accumulator-tree method
in the reference implementation."""
function count_crossings(endpoints::Vector{Int}, south_len::Int)
    south_len == 0 && return 0
    bit = zeros(Int, south_len)
    function bit_update!(i::Int)
        while i <= south_len
            bit[i] += 1
            i += i & (-i)
        end
    end
    function bit_query(i::Int)
        s = 0
        while i > 0
            s += bit[i]
            i -= i & (-i)
        end
        return s
    end
    cross = 0
    inserted = 0
    for pos in endpoints
        cross += inserted - bit_query(pos)
        bit_update!(pos)
        inserted += 1
    end
    return cross
end

function total_crossings(g::SugiGraph, order::SugiOrder)
    isempty(order.layers) && return 0
    return sum(
        bilayer_cross_count(g, order, r) for r = 1:(length(order.layers)-1);
        init = 0,
    )
end

function cross_count_two_vertices(g::SugiGraph, order::SugiOrder, v::Int, w::Int)
    crossings = 0
    for dir in (:in, :out)
        v_adj = [
            order.positions[n] for
            n in (dir === :in ? in_neighbors(g, v) : out_neighbors(g, v))
        ]
        w_adj = [
            order.positions[n] for
            n in (dir === :in ? in_neighbors(g, w) : out_neighbors(g, w))
        ]
        for i in v_adj, j in w_adj
            i > j && (crossings += 1)
        end
    end
    return crossings
end

function transpose!(g::SugiGraph, order::SugiOrder, move_down::Bool)
    nlayers = length(order.layers)
    improved = true
    ranks = move_down ? (1:nlayers) : (nlayers:-1:1)
    while improved
        improved = false
        for r in ranks
            layer = order.layers[r]
            for i = 1:(length(layer)-1)
                v, w = layer[i], layer[i+1]
                vw = cross_count_two_vertices(g, order, v, w)
                wv = cross_count_two_vertices(g, order, w, v)
                if vw > wv
                    improved = true
                    exchange!(order, r, i, i + 1)
                end
            end
        end
    end
end

function reduce_crossings_bilayer_sweep(
    g::SugiGraph,
    order::SugiOrder,
    cm::F,
    do_transpose::Bool,
) where {F}
    length(order.layers) <= 1 && return order
    best_crossings = total_crossings(g, order)
    best = copy(order)
    cur = order
    last_best = 0
    i = 0
    while true
        cur = order_layer(g, iseven(i), cur, cm)
        do_transpose && transpose!(g, cur, iseven(i))
        crossings = total_crossings(g, cur)
        if crossings < best_crossings
            best_crossings = crossings
            best = copy(cur)
            last_best = 0
        else
            last_best += 1
        end
        last_best == 4 && return best
        i += 1
    end
end

"""
    ordering(g, crossing_minimization, transpose)

Return a `Vector{Vector{Int}}` giving, for every rank, the vertices in that
rank ordered left-to-right so as to (heuristically) minimize edge crossings.
`crossing_minimization` is `:barycenter` or `:median`.
"""
function ordering(g::SugiGraph, crossing_minimization::Symbol, do_transpose::Bool)
    order = init_order(g)
    cm =
        crossing_minimization === :barycenter ? barycenter :
        crossing_minimization === :median ? median :
        throw(
            ArgumentError(
                "Unknown crossing_minimization :$crossing_minimization, " *
                "must be :barycenter or :median",
            ),
        )
    order = reduce_crossings_bilayer_sweep(g, order, cm, do_transpose)
    return order.layers
end
