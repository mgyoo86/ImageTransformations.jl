@testset "restrict" begin
    img = repeat(range(0, stop=1, length=100), 1, 100)
    tfm = recenter(RotMatrix(pi/8), center(img))

    for wv in [
        WarpedView(img, tfm),
        InvWarpedView(img, tfm)
    ]
        out = restrict(wv)
        ref = restrict(OffsetArray(collect(wv), axes(wv)))
        @test nearlysame(out, ref)
        @test out isa OffsetArray

        for dims in [1, (2, )]
            out = restrict(wv, dims)
            ref = restrict(OffsetArray(collect(wv), axes(wv)), dims)
            @test nearlysame(out, ref)
            @test out isa OffsetArray
        end
    end
end

macro maybe_test_broken(args...)
    if VERSION < v"1.10.0-DEV.0"
        return quote
            @test_broken $(esc(args...))
        end
    else
        return quote
            $(esc(args...))
        end
    end
end

@testset "Image resize" begin
    testcolor = (RGB,Gray)
    testtype = (Float32, Float64, N0f8, N0f16)

    @testset "Interface" begin
        function test_imresize_interface_core(img, outsz, args...; kargs...)
            img2 = @test_nowarn imresize(img, args...; kargs...)
            @test size(img2) == outsz
            @test eltype(img2) == eltype(img)
        end
        function test_imresize_interface(img, outsz, args...; kargs...)
            @maybe_test_broken @inferred imresize(img, args...; kargs...) # FIXME: @inferred failed
            test_imresize_interface_core(img, outsz, args...; kargs...)
        end
        function test_imresize_interface_broken(img, outsz, args...; kargs...)
            @test_broken @inferred imresize(img, args...; kargs...) # FIXME: @inferred failed
            test_imresize_interface_core(img, outsz, args...; kargs...)
        end
        for C in testcolor, T in testtype
            img = rand(C{T},10,10)

            test_imresize_interface(img, (5,5), (5,5))
            test_imresize_interface_broken(img, (5,5), (1:5,1:5)) # FIXME: @inferred failed
            test_imresize_interface(img, (5,5), 5,5)
            test_imresize_interface_broken(img, (5,5), 1:5,1:5) # FIXME: @inferred failed
            test_imresize_interface(img, (5,5), ratio = 0.5)
            test_imresize_interface(img, (20,20), ratio = 2)
            test_imresize_interface(img, (20,20), ratio = (2, 2))
            test_imresize_interface(img, (20,10), ratio = (2, 1))
            test_imresize_interface(img, (10,10), ())
            test_imresize_interface(img, (5,10), 5)
            test_imresize_interface(img, (5,10), (5,))
            test_imresize_interface_broken(img, (5,10), 1:5) # FIXME: @inferred failed
            test_imresize_interface_broken(img, (5,10), (1:5,)) # FIXME: @inferred failed

            @test_throws MethodError imresize(img,5.0,5.0)
            @test_throws MethodError imresize(img,(5.0,5.0))
            @test_throws MethodError imresize(img,(5, 5.0))
            @test_throws MethodError imresize(img,[5,5])
            @test_throws UndefKeywordError imresize(img)
            @test_throws DimensionMismatch imresize(img,(5,5,5))
            @test_throws ArgumentError imresize(img, ratio = -0.5)
            @test_throws ArgumentError imresize(img, ratio = (-0.5, 1))
            @test_throws DimensionMismatch imresize(img, ratio=(5,5,5))
            @test_throws DimensionMismatch imresize(img, (5,5,1))
        end
    end

    @testset "Numerical" begin
        # RGB is skipped
        for C in (Gray,), T in testtype
            A = [1 0; 0 1] .|> C{T}
            @test imresize(A, (1, 1)) ≈ reshape([0.5], 1, 1) .|> C{T}
            # if only 1 of 4 pixels is nonzero, check that you get 1/4 the
            # value (no matter where it is)
            for i = 1:4
                fill!(A, 0)
                A[i] = 1
                A = C{T}.(A)
                @test imresize(A, (1, 1)) ≈ reshape([0.25], 1, 1) .|> C{T}
            end
            A = [1 0; 0 0] .|> C{T}
            @test imresize(A, (2, 1)) ≈ reshape([0.5, 0], (2, 1)) .|> C{T}
            @test imresize(A, (1, 2)) ≈ reshape([0.5, 0], (1, 2)) .|> C{T}
            A = [1 0 0; 0 0 0; 0 0 0] .|> C{T}
            @test imresize(A, (2, 2)) ≈ [0.75^2 0; 0 0] .|> C{T}

            A = ones(5,5) .|> C{T}
            for l2 = 3:7, l1 = 3:7
                R = imresize(A, (l1, l2))
                @test all(x->x==1, R)
            end
            for l2 = 3:7, l1 = 3:7
                R = imresize(A, (0:l1-1, 0:l2-1))
                @test all(x->x==1, R)
                @test axes(R) == (0:l1-1, 0:l2-1)
            end
            for l1 = 3:7
                R = imresize(A, (0:l1-1,))
                @test all(x->x==1, R)
                @test axes(R) == (0:l1-1, 1:5)
            end

            R = imresize(A, (2:6, 0:4))
            @test all(x->x==1, R)
            @test axes(R) == (2:6, 0:4)
            R = imresize(A, ())
            @test all(x->x==1, R)
            @test axes(R) == axes(A)
            @test !(R === A)
            Ao = OffsetArray(A, -2:2, 0:4)
            R = imresize(Ao, (5,5))
            @test axes(R) === axes(A)
            R = imresize(Ao, axes(Ao))
            @test axes(R) === axes(Ao)
            @test !(R === A)
            img = reshape([0.5])
            R = imresize(img, ())
            @test ndims(R) == 0
            @test !(R === A)
        end

    @testset "Interpolation" begin
        img = rand(16,16)
        out = imresize(img, (128,128), method=Lanczos4OpenCV())
        @test size(out) == (128,128)

        out = imresize(img, (128,128), method=Linear())
        @test size(out) == (128,128)

        out = imresize(img, (16,16), method=Lanczos4OpenCV())
        @test size(out) == (16,16)

        #test default behavior (default backend is FastInterpolations linear)
        @test imresize(img, (128,128)) == imresize(img, (128,128), method=FI.LinearInterp())
        # FI linear agrees with Interpolations linear to interpolation round-off
        @test imresize(img, (128,128)) ≈ imresize(img, (128,128), method=Linear())

        # test that out-of-place and in-place produce the same result.
        resized = zeros(eltype(img), 128, 128)
        @test imresize(img, (128, 128)) == imresize!(resized, img)
        @test imresize(img, (128, 128), method=Linear()) == imresize!(resized, img, method=Linear())
        @test imresize(img, (128, 128), method=BSpline(Linear())) == imresize!(resized, img, method=BSpline(Linear()))
        @test imresize(img, (128, 128), method=Lanczos4OpenCV()) == imresize!(resized, img, method=Lanczos4OpenCV())

        #check error handling
        @test_throws ArgumentError imresize(img, BSpline(Linear()))
        @test_throws ArgumentError imresize(img, Linear())

        #consisency checks
        @test imresize(img, (128, 128), method=Linear()) == imresize(OffsetArray(img, -1, -1), (128, 128), method=Linear())
        @test imresize(img, (128, 128), method=BSpline(Linear())) == imresize(OffsetArray(img, -1, -1), (128, 128), method=BSpline(Linear()))
        @test imresize(img, (128, 128), method=Lanczos4OpenCV()) == imresize(OffsetArray(img, -1, -1), (128, 128), method=Lanczos4OpenCV())

        out = imresize(img, (0:127, 0:127), method=Linear())
        @test axes(out) == (0:127, 0:127)
        @test OffsetArrays.no_offset_view(out) == imresize(img, (128, 128), method=Linear())

        out = imresize(img, (0:127, 0:127), method=BSpline(Linear()))
        @test axes(out) == (0:127, 0:127)
        @test OffsetArrays.no_offset_view(out) == imresize(img, (128, 128), method=BSpline(Linear()))

        out = imresize(img, (0:127, 0:127), method=Lanczos4OpenCV())
        @test axes(out) == (0:127, 0:127)
        @test OffsetArrays.no_offset_view(out) == imresize(img, (128, 128), method=Lanczos4OpenCV())
        end
    end

    @testset "method pass-through: every backend/method forwards & computes" begin
        # Widening imresize!'s `method` Union to admit FastInterpolations methods
        # and flipping the default must not disturb dispatch of the existing
        # Interpolations.jl methods. On a floating-point image every method should
        # resize (down, up, in-place) without throwing.
        methods = (
            FI.LinearInterp(), FI.CubicInterp(),
            Constant(), Linear(),
            BSpline(Constant()), BSpline(Linear()),
            Quadratic(Reflect(OnCell())), Quadratic(InPlace(OnCell())),
            Cubic(Line(OnGrid())), BSpline(Cubic(Line(OnGrid()))),
            Lanczos4OpenCV(), Lanczos(4),
        )
        img = rand(32, 32)
        for m in methods
            @test size(imresize(img, (16, 16); method = m)) == (16, 16)
            @test size(imresize(img, (64, 64); method = m)) == (64, 64)
            @test size(imresize!(zeros(16, 16), img; method = m)) == (16, 16)
        end

        # Non-overshooting methods also preserve fixed-point output. (Cubic /
        # Lanczos ring below 0, which N0f8 can't represent — a property of the
        # interpolation + eltype, not of this dispatch, so those stay float-only.)
        safe = (FI.LinearInterp(), Constant(), Linear(), BSpline(Constant()), BSpline(Linear()))
        imgq = rand(Gray{N0f8}, 32, 32)
        for m in safe
            r = imresize(imgq, (16, 16); method = m)
            @test size(r) == (16, 16)
            @test eltype(r) == Gray{N0f8}
        end
    end

    @testset "special RGB/Gray types (#97)" begin
        ori = repeat(distinguishable_colors(10), inner=(1, 10))
        for T in (
            RGB, BGR, RGBX, XRGB,
            ARGB, RGBA,
            RGB24, ARGB32,
        )
            img = T.(ori)
            out = @inferred imresize(img, ratio=2)
            @test eltype(out) <: T
            ref = imresize(ori, ratio=2)
            @test ref ≈ RGB.(out)
        end
        for T in (Gray, AGray, GrayA, Gray24)
            img = T.(ori)
            out = @inferred imresize(img, ratio=2)
            @test eltype(out) <: T
            ref = imresize(Gray.(ori), ratio=2)
            @test ref ≈ Gray.(out)
        end
    end

    @testset "In-place resizing should not modify original image" begin
        for c in testcolor
            image = rand(c, 128, 128)
            original = copy(image)
            out = zeros(eltype(image), 32, 32)

            methods = (
                Constant(), Linear(),
                Quadratic(Reflect(OnCell())),
                Quadratic(InPlace(OnCell())),
                Cubic(Line(OnGrid())), Lanczos4OpenCV())
            for method in methods
                imresize!(out, image, method=method)
                @test image == original
            end
        end
    end

    @testset "FastInterpolations backend" begin
        # FI linear (imresize's default engine) agrees with Interpolations
        # bilinear to interpolation round-off; fixed-point within one level.
        img = rand(16, 16)
        @test imresize(img, (8, 8);   method = FI.LinearInterp()) ≈ imresize(img, (8, 8);   method = Linear())
        @test imresize(img, (37, 37); method = FI.LinearInterp()) ≈ imresize(img, (37, 37); method = Linear())

        imgq = rand(Gray{N0f8}, 16, 16)
        fi = gray.(imresize(imgq, (8, 8); method = FI.LinearInterp()))
        ip = gray.(imresize(imgq, (8, 8); method = Linear()))
        @test maximum(abs, Float64.(fi) .- Float64.(ip)) <= 1 / 255 + 1e-9

        # offset input is handled like the plain array
        @test imresize(OffsetArray(img, -3, 2), (37, 37); method = FI.LinearInterp()) ≈
              imresize(img, (37, 37); method = FI.LinearInterp())

        # imresize! does not mutate the source
        src = rand(40, 40); original = copy(src)
        imresize!(zeros(13, 13), src; method = FI.CubicInterp())
        @test src == original
    end
end
