# Getting Started

Sugiyama.jl only computes layouts, so plotting is left to other packages.
Below we use the [Makie](https://docs.makie.org/stable/) backend CairoMakie
with [GraphMakie.jl](https://github.com/JuliaPlots/GraphMakie.jl) for plotting,
and [Graphs.jl](https://github.com/JuliaGraphs/Graphs.jl) to build graphs. Any
plotting package that accepts vertex positions works; see
[Plotting with CausalStructures](#plotting-with-causalstructures) for an
example with
[CausalStructures.jl](https://github.com/BjarkeHautop/CausalStructures.jl)
instead:

```@example quick
using Sugiyama
using Graphs
using CairoMakie
using GraphMakie
```

`SugiyamaLayout` follows the same "callable struct" convention as
[NetworkLayout.jl](https://github.com/JuliaGraphs/NetworkLayout.jl), so it can
be passed directly as the `layout` keyword to `graphplot`.

## Laying out an adjacency matrix

`sugiyama` (and the `SugiyamaLayout` callable) take the adjacency matrix of a
directed graph and return one coordinate per vertex, as a
`Vector{Point{2,Float64}}`:

```@example quick
adj = [0 1 1 0;
       0 0 0 1;
       0 0 0 1;
       0 0 0 0]

positions = sugiyama(adj)
```

Vertex `i` of `adj` corresponds to `positions[i]`. Here vertex 1 has two
children (2 and 3), which both point to vertex 4, so vertices 2 and 3 land
on the same rank, side by side, above vertex 4:

```@example quick
g = SimpleDiGraph(adj)
graphplot(g; layout = SugiyamaLayout(), ilabels = repr.(1:nv(g)))
```

## Using a `Graphs.jl` graph

An `AbstractGraph` can be passed directly instead of an adjacency matrix, to
`sugiyama`/`SugiyamaLayout` as well as to `graphplot`:

```@example quick
sugiyama(g)
```

## Customizing the layout

Both `sugiyama` and `SugiyamaLayout` accept keyword arguments to control node
spacing, direction, and the ranking/crossing-minimization heuristics used
internally. For example, laying out top-to-bottom instead of left-to-right:

```@example quick
graphplot(g; layout = SugiyamaLayout(; direction = :down), ilabels = repr.(1:nv(g)))
```

See the [Reference](@ref reference) for the full list of keyword arguments.

## Cycles

Cycles are broken internally (by implicitly reversing edges) so that any
directed graph can be laid out, not just DAGs:

```@example quick
cyclic = SimpleDiGraph(3)
add_edge!(cyclic, 1, 2)
add_edge!(cyclic, 2, 3)
add_edge!(cyclic, 3, 1)

graphplot(cyclic; layout = SugiyamaLayout(), ilabels = repr.(1:nv(cyclic)))
```

## Disconnected graphs

Weakly connected components are laid out independently and placed side by
side:

```@example quick
disconnected = SimpleDiGraph(4)
add_edge!(disconnected, 1, 2)
add_edge!(disconnected, 3, 4)

graphplot(disconnected; layout = SugiyamaLayout(), ilabels = repr.(1:nv(disconnected)))
```

## Plotting with CausalStructures

If [CausalStructures.jl](https://github.com/BjarkeHautop/CausalStructures.jl)
and Sugiyama.jl are both loaded, `plot` uses the Sugiyama layout for DAGs,
including its edge routing. More examples are in the [Gallery](10-gallery.md).

```@example quick
using CausalStructures

dag = DAG("A --> X, A --> B, X --> Y, B --> Y, A --> Y")
plot(dag)
```

## Edge routing

Edges spanning more than one rank are routed around the vertices in between.
[`sugiyama_paths`](@ref) returns these routes along with the positions, as a
`Dict` from each edge `(i, j)` to a polyline: `positions[i]`, one bend point
for each rank the edge passes, and `positions[j]`. Below, the edge from 1 to
3 passes the rank of vertex 2:

```@example quick
chain = [0 1 1;
         0 0 1;
         0 0 0]

positions, edge_paths = sugiyama_paths(chain)
edge_paths[(1, 3)]
```
