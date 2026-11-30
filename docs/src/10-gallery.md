# Gallery

Example layouts of different directed graphs, plotted with
[CausalStructures.jl](https://github.com/BjarkeHautop/CausalStructures.jl).
When Sugiyama.jl is loaded, CausalStructures uses it as the default layout for
DAGs:

```@example gallery
using Sugiyama
using CausalStructures
using CairoMakie
using NetworkLayout
using StableRNGs
```

## Causal DAGs

The DAG from Figure 6.5 of Peters, Janzing & Schölkopf (2017),
*Elements of Causal Inference*:

```@example gallery
dag = DAG("C --> X, A --> X + K, X --> F + D, K --> Y, D --> Y + G, Y --> H")
plot(dag)
```

M-bias:

```@example gallery
plot(DAG("U1 --> X + M, U2 --> M + Y, X --> Y"))
```

Front-door:

```@example gallery
plot(DAG("U --> X + Y, X --> M, M --> Y"))
```

Time-varying treatment:

```@example gallery
plot(DAG("L0 --> A0 + L1 + Y, A0 --> L1 + A1 + Y, L1 --> A1 + Y, A1 --> Y"))
```

## Long edges

Edges spanning several ranks are routed around the vertices in between:

```@example gallery
plot(DAG("A --> B --> C --> D --> E, A --> E, B --> D, A --> C + F, F --> E"))
```

## Comparison with stress majorization

A random DAG drawn with `:stress` from NetworkLayout.jl and with `:sugiyama`:

```@example gallery
function side_by_side(dag)
    fig = Figure(size = (900, 450))
    plot!(Axis(fig[1, 1]; aspect = DataAspect(), title = ":stress"), dag; layout = :stress)
    plot!(Axis(fig[1, 2]; aspect = DataAspect(), title = ":sugiyama"), dag)
    Makie.hidedecorations!.(fig.content)
    Makie.hidespines!.(fig.content)
    return fig
end

side_by_side(generate_graph(StableRNG(5), 10; m = 15))
```

## Larger random DAGs

Larger graphs have many vertices per rank, so they fit a wide figure better
when the ranks flow downwards. Keyword arguments for `sugiyama` are passed with
`layout_kwargs`:

```@example gallery
plot(generate_graph(StableRNG(1), 15; m = 25);
    layout_kwargs = (; direction = :down),
    fig_size = (900, 600),
)
```

```@example gallery
plot(generate_graph(StableRNG(3), 25; m = 40);
    layout_kwargs = (; direction = :down),
    fig_size = (1000, 700),
)
```
