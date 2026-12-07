#include <vtkActorCollection.h>
#include <vtkCamera.h>
#include <vtkMatrix4x4.h>
#include <vtkShaderProperty.h>
#include <vtkUnsignedCharArray.h>
#include <vtkCellArray.h>
#include <sstream>
#include <iomanip>
// SPDX-License-Identifier: BSD-3-Clause
// Export-only capture of the original retained VTK mapper pipeline.
// VTK: Copyright (c) Ken Martin, Will Schroeder, Bill Lorensen.
#include <vtkActor.h>
#include <vtkCommand.h>
#include <vtkNew.h>
#include <vtkObjectFactory.h>
#include <vtkOpenGLCellToVTKCellMap.h>
#include <vtkOpenGLGL2PSHelper.h>
#include <vtkOpenGLGL2PSExporter.h>
#include <vtkOpenGLGL2PSHelperImpl.h>
#include <vtkImageData.h>
#include <vtkRenderWindow.h>
#include <vtkTextProperty.h>
#include <vtkTextRenderer.h>
#include <vtk_gl2ps.h>
#include <vtksys/SystemTools.hxx>
#include <cstdio>
#include <vtkOpenGLHelper.h>
#include <vtkOpenGLIndexBufferObject.h>
#include <vtkOpenGLPolyDataMapper.h>
#include <vtkOpenGLRenderWindow.h>
#include <vtkOpenGLShaderCache.h>
#include <vtkOpenGLVertexArrayObject.h>
#include <vtkOpenGLVertexBufferObjectGroup.h>
#include <vtkProperty.h>
#include <vtkPropCollection.h>
#include <vtkRenderer.h>
#include <vtkShader.h>
#include <vtkShaderProgram.h>
#include <vtkTransformFeedback.h>
#include <vtk_glew.h>
#include <stdexcept>
#include <string>
#include "gx3de_private_gl2ps_digest.h"
#if defined(__unix__) || defined(__APPLE__)
#include <dlfcn.h>
#endif

static bool gx3de_pdf_rgba_backend_ready() noexcept;
static bool gx3de_pdf_raster_context_ready() noexcept;

// Preserve VTK 9.3's original background/capture protocol while checking its
// actual C stream. Upstream WriteData ignores fflush/ferror/fclose results;
// gl2psEndPage can report success even when the output was truncated by EFBIG.
class gx3de_checked_vector_helper : public vtkOpenGLGL2PSHelperImpl {
public:
    static gx3de_checked_vector_helper* New();
    vtkTypeMacro(gx3de_checked_vector_helper, vtkOpenGLGL2PSHelperImpl);
    void configure(vtkRenderWindow* window, bool text_as_path) {
        this->SetTextAsPath(text_as_path);
        this->SetRenderWindow(window);
        this->SetPointSizeFactor(1.f);
        this->SetLineWidthFactor(1.f);
    }
    void DrawString(const std::string& text, vtkTextProperty* property, double anchor[3],
        double background_depth, vtkRenderer* renderer) override {
        auto* text_renderer = vtkTextRenderer::GetInstance();
        if (text.empty() || !std::isfinite(anchor[0]) || !std::isfinite(anchor[1]) ||
            anchor[2] != -1. || !std::isfinite(background_depth) ||
            std::abs(background_depth-(-1.+1.e-6))>1.e-12 || !text_renderer ||
            gl2psGetFileFormat() != GL2PS_PDF) {
            this->Superclass::DrawString(text, property, anchor, background_depth, renderer);
            return;
        }
        // Preserve the actual native overlay draw order, including overlapping
        // labels: each original later background/text pair stays in front of
        // the previous pair, and every pair stays in front of model depth [0,1].
        // At most 10,000 pairs keep the 0.01 gap above GL2PS's normalized BSP
        // coincidence tolerance. This changes only private export sort depth.
        if (foreground_count >= 10000) throw std::runtime_error("Native vector overlay count exceeds its export budget");
        const double text_depth = -1. - .02 * foreground_count++;
        const double fill_depth = text_depth + .01;
        const int dpi = this->RenderWindow->GetDPI();
        // Stock PDF text uses raw single-byte MacRoman literals. Preserve
        // native UTF-8 and literal punctuation through the original renderer;
        // do not reinterpret labels as PDF syntax or replace their glyphs.
        const bool native_literal = std::any_of(text.begin(),text.end(),[](unsigned char value) {
            return value<0x20 || value>0x7e || value=='(' || value==')' || value=='\\';
        });
        if (this->TextAsPath || native_literal || text.find('\n')!=std::string::npos ||
            text_renderer->DetectBackend(text)==vtkTextRenderer::MathText) {
            // Retain the exact native text/layout/background owner as RGBA
            // annotations in this explicitly hybrid PDF. VTK 9.3's glyph-path
            // PDF special emits invalid opacity/resources; its supported image
            // primitive preserves the original rendered rows and shaping.
            vtkNew<vtkImageData> image; int text_dimensions[2];
            if (!text_renderer->RenderString(property, text, image, text_dimensions, dpi))
                throw std::runtime_error("Native foreground text rendering is unavailable");
            int dimensions[3], extent[6]; image->GetDimensions(dimensions); image->GetExtent(extent);
            if (dimensions[0]<1 || dimensions[1]<1 || dimensions[2]!=1 ||
                image->GetScalarType()!=VTK_UNSIGNED_CHAR || image->GetNumberOfScalarComponents()!=4 ||
                uint64_t(dimensions[0])*uint64_t(dimensions[1])>4194304)
                throw std::runtime_error("Native foreground text image exceeds its bounded RGBA profile");
            const uint64_t pixels = uint64_t(dimensions[0])*uint64_t(dimensions[1]);
            if (annotation_pixels>8388608-pixels)
                throw std::runtime_error("Native foreground annotation images exceed their export budget");
            annotation_pixels += pixels;
            vtkNew<vtkImageData> converted; converted->SetDimensions(dimensions);
            converted->AllocateScalars(VTK_FLOAT, 4);
            const auto* input = static_cast<const unsigned char*>(image->GetScalarPointer());
            auto* output = static_cast<float*>(converted->GetScalarPointer());
            if (!input || !output) throw std::runtime_error("Native foreground text pixels are unavailable");
            for (uint64_t i=0; i<pixels*4; ++i) output[i]=float(input[i])/255.f;
            double position[3] = {anchor[0]+extent[0], anchor[1]+extent[2], text_depth};
            this->DrawImage(converted, position);
            return;
        }
        if (property->GetBackgroundOpacity() > 0.) {
            // The original background uses the oriented property and original
            // string. Its metrics must not be replaced by baseline metrics.
            vtkTextRenderer::Metrics metrics;
            if (!text_renderer->GetMetrics(property, text, metrics, dpi))
                throw std::runtime_error("Native vector overlay background metrics are unavailable");
            double colour[4]; property->GetBackgroundColor(colour);
            colour[3] = property->GetBackgroundOpacity();
            GL2PSvertex vertices[5]{};
            const int corners[4][2] = {{metrics.TopLeft[0], metrics.TopLeft[1]},
                {metrics.BottomLeft[0], metrics.BottomLeft[1]},
                {metrics.BottomRight[0], metrics.BottomRight[1]},
                {metrics.TopRight[0], metrics.TopRight[1]}};
            for (int i=0; i<4; ++i) {
                vertices[i].xyz[0] = static_cast<float>(anchor[0]+corners[i][0]);
                vertices[i].xyz[1] = static_cast<float>(anchor[1]+corners[i][1]);
                vertices[i].xyz[2] = static_cast<float>(fill_depth);
                for (int c=0; c<4; ++c) vertices[i].rgba[c] = static_cast<float>(colour[c]);
            }
            vertices[4] = vertices[0];
            gl2psAddPolyPrimitive(GL2PS_TRIANGLE, 3, vertices, 0, 0, 0, 0xffff, 0, 0, 0, 0, 0);
            gl2psAddPolyPrimitive(GL2PS_TRIANGLE, 3, vertices+2, 0, 0, 0, 0xffff, 0, 0, 0, 0, 0);
        }
        std::string prepared = text;
        const bool aligned = property->GetJustification()!=VTK_TEXT_LEFT ||
            property->GetVerticalJustification()!=VTK_TEXT_BOTTOM;
        // Match the original centered PDF BL route's literal preparation; its
        // left/bottom route retains the original incoming string instead.
        if (aligned) std::replace(prepared.begin(), prepared.end(), '\n', ' ');
        std::string metric_text = prepared;
        std::replace(metric_text.begin(), metric_text.end(), '\n', ' ');
        vtkNew<vtkTextProperty> metrics_property; metrics_property->ShallowCopy(property);
        metrics_property->SetOrientation(0.);
        vtkTextRenderer::Metrics original;
        if (!text_renderer->GetMetrics(metrics_property, metric_text, original, dpi))
            throw std::runtime_error("Native vector overlay baseline metrics are unavailable");
        double baseline[2] = {anchor[0], anchor[1]};
        const double width = original.BoundingBox[1]-original.BoundingBox[0]+1;
        const double height = original.BoundingBox[3]-original.BoundingBox[2]+1;
        if (property->GetJustification()==VTK_TEXT_CENTERED) baseline[0]-=width/2;
        else if (property->GetJustification()==VTK_TEXT_RIGHT) baseline[0]-=width;
        if (property->GetVerticalJustification()==VTK_TEXT_CENTERED) baseline[1]-=height/2;
        else if (property->GetVerticalJustification()==VTK_TEXT_TOP) baseline[1]-=height;
        baseline[0]-=original.Descent[0]; baseline[1]-=original.Descent[1];
        if (aligned) {
            // Preserve GL2PS 1.4.2's actual BL rotation sequence, including its
            // float anchor/baseline/angle and double C trigonometric calls.
            // Plain text stores the resulting baseline as float; bound that
            // unavoidable transport rounding rather than claiming bit identity.
            const float x = static_cast<float>(anchor[0]), y = static_cast<float>(anchor[1]);
            const float bx = static_cast<float>(baseline[0]), by = static_cast<float>(baseline[1]);
            const float angle = static_cast<float>(property->GetOrientation());
            baseline[0] = bx; baseline[1] = by;
            if (angle!=0.f) {
                const float dx = x-bx, dy = y-by;
                const float direction = static_cast<float>(std::atan2(double(dy), double(dx)));
                const float radius = static_cast<float>(std::sqrt(double(dy*dy+dx*dx)));
                const float radians = 3.141593F*angle/180.F;
                const float rotated = direction+radians;
                baseline[0] = double(bx)+double(radius)*(std::cos(double(direction))-std::cos(double(rotated)));
                baseline[1] = double(by)+double(radius)*(std::sin(double(direction))-std::sin(double(rotated)));
            }
        }
        vtkNew<vtkTextProperty> delegated; delegated->ShallowCopy(property);
        delegated->SetJustificationToLeft(); delegated->SetVerticalJustificationToBottom();
        delegated->SetBackgroundOpacity(0.);
        metrics_property->ShallowCopy(delegated); metrics_property->SetOrientation(0.);
        vtkTextRenderer::Metrics converted;
        if (!text_renderer->GetMetrics(metrics_property, metric_text, converted, dpi))
            throw std::runtime_error("Native vector delegated baseline metrics are unavailable");
        double position[3] = {baseline[0]+converted.Descent[0], baseline[1]+converted.Descent[1], text_depth};
        for (int axis=0; axis<2; ++axis) {
            // The original helper casts its anchor before subtracting Descent
            // in GLfloat. Bound that complete transport, plus both six-decimal
            // PDF output roundings, rather than only float(baseline).
            float emitted = static_cast<float>(position[axis]);
            emitted -= converted.Descent[axis];
            if (!std::isfinite(position[axis]) || !std::isfinite(emitted) ||
                std::abs(double(emitted)-baseline[axis])+1.e-6>.001)
                throw std::runtime_error("Native vector text baseline exceeds its subpixel transport budget");
        }
        // LEFT/BOTTOM makes the original helper use its single-sort-point text
        // route. The PDF BL auxiliary vertex (fixed Z0) cannot be split by BSP
        // into geometry, and the original font, angle and shaping are retained.
        this->Superclass::DrawString(prepared, delegated, position, fill_depth, renderer);
    }
private:
    unsigned int foreground_count = 0;
    uint64_t annotation_pixels = 0;
};
vtkStandardNewMacro(gx3de_checked_vector_helper);

class gx3de_checked_vector_exporter : public vtkOpenGLGL2PSExporter {
public:
    static gx3de_checked_vector_exporter* New();
    vtkTypeMacro(gx3de_checked_vector_exporter, vtkOpenGLGL2PSExporter);
    bool complete = false;
    const gx3de_target* complete_frame = nullptr;
protected:
    struct write_scope {
        FILE* file = nullptr;
        vtkOpenGLGL2PSHelper* helper = nullptr;
        bool active_page = false;
        ~write_scope() noexcept {
            if (active_page) {try {gl2psEndPage();} catch (...) {}}
            if (helper) {try {helper->SetInstance(nullptr);} catch (...) {}}
            if (file) std::fclose(file);
        }
    };
    void WriteData() override {
        complete = false;
        if (!this->FilePrefix || this->FileFormat != PDF_FILE || this->Compress)
            throw std::runtime_error("Native checked export requires an uncompressed PDF staging file");
        const std::string filename = std::string(this->FilePrefix) + ".pdf";
        write_scope custody;
        custody.file = vtksys::SystemTools::Fopen(filename, "wb");
        if (!custody.file) throw std::runtime_error("Native vector staging file could not be opened");
        const std::string title = this->Title && this->Title[0] ? this->Title : "GX-TXT native export";
        GLint options = static_cast<GLint>(this->GetGL2PSOptions());
        const int* size = this->RenderWindow->GetSize();
        GLint viewport[4] = {0, 0, size[0], size[1]};
        vtkSmartPointer<gx3de_checked_vector_helper> helper;
        if(!complete_frame)helper=vtkSmartPointer<gx3de_checked_vector_helper>::New();
        // Declare custody after helper so it clears the global instance before
        // the original reference-counted helper is released on every exit.
        struct helper_scope {
            write_scope& owner;
            ~helper_scope() noexcept {
                if (owner.active_page) {try {gl2psEndPage();} catch (...) {} owner.active_page = false;}
                if (owner.helper) {try {owner.helper->SetInstance(nullptr);} catch (...) {} owner.helper = nullptr;}
            }
        } helper_custody{custody};
        vtkNew<vtkImageData> background;
        if (complete_frame) {
            // An unsupported scene retains its entire already-completed native
            // frame, including foreground text. It never passes through a
            // partially supported annotation capture or a model-only image.
            const uint64_t pixels=uint64_t(size[0])*uint64_t(size[1]);
            if (pixels>22369621 || complete_frame->width!=uint32_t(size[0]) ||
                complete_frame->height!=uint32_t(size[1]) || complete_frame->rgba.size()!=pixels*4)
                throw std::runtime_error("Native complete-frame export exceeds its bounded profile");
            background->SetDimensions(size[0],size[1],1); background->AllocateScalars(VTK_FLOAT,3);
            auto* output=static_cast<float*>(background->GetScalarPointer());
            if(!output)throw std::runtime_error("Native complete-frame export pixels are unavailable");
            for(int y=0;y<size[1];++y)for(int x=0;x<size[0];++x) {
                const size_t source=(size_t(size[1]-1-y)*size[0]+x)*4;
                if(complete_frame->rgba[source+3]!=255)
                    throw std::runtime_error("Native complete-frame PDF requires an opaque completed frame");
                const size_t destination=(size_t(y)*size[0]+x)*3;
                for(int c=0;c<3;++c)output[destination+c]=float(complete_frame->rgba[source+c])/255.f;
            }
        } else {
            custody.helper = helper;
            helper->SetInstance(helper);
            helper->configure(this->RenderWindow, this->TextAsPath);
            if (!this->RasterizeBackground(background))
                throw std::runtime_error("Native vector background capture failed");
        }
        options |= GL2PS_NO_OPENGL_CONTEXT | GL2PS_NO_BLENDING;
        options &= ~GL2PS_DRAW_BACKGROUND;
        const auto started = gl2psBeginPage(title.c_str(), "VTK", viewport,
            static_cast<GLint>(this->GetGL2PSFormat()), static_cast<GLint>(this->GetGL2PSSort()),
            options, GL_RGBA, 0, nullptr, 0, 0, 0, 0, custody.file, filename.c_str());
        if (started != GL2PS_SUCCESS) throw std::runtime_error("Native vector page initialization failed");
        custody.active_page = true;
        if (background->GetNumberOfPoints() > 0) {
            int dimensions[3]; background->GetDimensions(dimensions);
            GL2PSvertex position{}; position.xyz[2] = 1.f;
            gl2psForceRasterPos(&position);
            if(gl2psDrawPixels(dimensions[0], dimensions[1], 0, 0, GL_RGB, GL_FLOAT, background->GetScalarPointer())!=GL2PS_SUCCESS)
                throw std::runtime_error("Native PDF background image serialization failed");
            background->ReleaseData();
        }
        if (!complete_frame && !this->CaptureVectorProps()) throw std::runtime_error("Native vector prop capture failed");
        const auto ended = gl2psEndPage(); custody.active_page = false;
        if (custody.helper) {helper->SetInstance(nullptr); custody.helper = nullptr;}
        const bool flushed = std::fflush(custody.file) == 0;
        const bool stream_error = std::ferror(custody.file) != 0;
        FILE* file = custody.file; custody.file = nullptr;
        const bool closed = std::fclose(file) == 0;
        if (ended != GL2PS_SUCCESS || !flushed || stream_error || !closed)
            throw std::runtime_error("Native vector staging write did not complete");
        if (!complete_frame) this->RenderWindow->Render();
        complete = true;
    }
};
vtkStandardNewMacro(gx3de_checked_vector_exporter);

// Device-space bounds include the complete primitive hull. With positive
// clip W, projected lines and triangles stay inside their vertex bounds.
struct gx3de_vector_footprint {
    double left=0., bottom=0., right=0., top=0.;
    bool present=false;
    void add(double x,double y) {
        if(!std::isfinite(x) || !std::isfinite(y))
            throw std::runtime_error("Native vector footprint is not finite");
        if(!present){left=right=x;bottom=top=y;present=true;}
        else {left=std::min(left,x);right=std::max(right,x);
              bottom=std::min(bottom,y);top=std::max(top,y);}
    }
    bool separated(const gx3de_vector_footprint& other,double margin) const {
        return present && other.present && std::isfinite(margin) && margin>=0. &&
            (right+margin<other.left || left-margin>other.right ||
             top+margin<other.bottom || bottom-margin>other.top);
    }
};

// A CPU-only view for the original helper. Its base owns no GPU or raw buffer;
// the vector lives through the synchronous helper call and retains exact
// position/RGBA values while excluding the private clipping proof channel.
class gx3de_vector_feedback_view : public vtkTransformFeedback {
public:
    static gx3de_vector_feedback_view* New();
    vtkTypeMacro(gx3de_vector_feedback_view,vtkTransformFeedback);
    std::vector<float> vertices;
    void* GetBufferData() override {return vertices.data();}
};
vtkStandardNewMacro(gx3de_vector_feedback_view);

class gx3de_vector_export_mapper : public vtkOpenGLPolyDataMapper {
public:
    static gx3de_vector_export_mapper* New();
    vtkTypeMacro(gx3de_vector_export_mapper, vtkOpenGLPolyDataMapper);
    size_t captured_vertices = 0;
    vtkCamera* expected_camera = nullptr;
    int expected_clip_planes=0;
    gx3de_vector_footprint navigation_footprint;
    double footprint_margin=0.;
    std::string failure;
    bool capture_pass = false;
    bool piece_started = false;
    vtkTransformFeedback* active_feedback = nullptr;
    void RenderPiece(vtkRenderer* ren, vtkActor* actor) override {
        auto* helper = vtkOpenGLGL2PSHelper::GetInstance();
        if (helper && helper->GetActiveState() == vtkOpenGLGL2PSHelper::Background) return;
        capture_pass = helper && helper->GetActiveState() == vtkOpenGLGL2PSHelper::Capture &&
            ren->GetActiveCamera() == expected_camera;
        try { this->Superclass::RenderPiece(ren, actor); }
        catch (const std::exception& error) {
            if (failure.empty()) failure = error.what();
            if (active_feedback) {
                // Do not repeat a failed GPU transfer during unwinding.
                try {
                    GLboolean active=GL_FALSE;
                    glGetBooleanv(GL_TRANSFORM_FEEDBACK_ACTIVE,&active);
                    if(active)glEndTransformFeedback();
                    active_feedback->ReleaseGraphicsResources();
                    active_feedback->ReleaseBufferData();
                } catch (...) { /* The primary failure still refuses the export. */ }
                active_feedback = nullptr;
            }
            if (piece_started) {
                try { this->Superclass::RenderPieceFinish(ren, actor); }
                catch (...) { /* Preserve the original capture failure. */ }
            }
        }
        piece_started = false;
        capture_pass = false;
    }
protected:
    void RenderPieceStart(vtkRenderer* ren, vtkActor* actor) override {
        this->Superclass::RenderPieceStart(ren, actor); piece_started = true;
    }
    void RenderPieceFinish(vtkRenderer* ren, vtkActor* actor) override {
        this->Superclass::RenderPieceFinish(ren, actor); piece_started = false;
    }
    bool HaveWideLines(vtkRenderer* ren, vtkActor* actor) override {
        return capture_pass ? false : this->Superclass::HaveWideLines(ren, actor);
    }
    void UpdateShaders(vtkOpenGLHelper& cell, vtkRenderer* ren, vtkActor* actor) override {
        auto* helper = vtkOpenGLGL2PSHelper::GetInstance();
        if (!capture_pass) {
            this->Superclass::UpdateShaders(cell, ren, actor); return;
        }
        cell.VAO->Bind(); this->LastBoundBO = &cell;
        vtkNew<vtkShader> vertex; vertex->SetType(vtkShader::Vertex);
        vtkNew<vtkShader> geometry; geometry->SetType(vtkShader::Geometry);
        vtkNew<vtkShader> fragment; fragment->SetType(vtkShader::Fragment);
        std::map<vtkShader::Type, vtkShader*> shaders{{vtkShader::Vertex, vertex},
            {vtkShader::Geometry, geometry}, {vtkShader::Fragment, fragment}};
        this->BuildShaders(shaders, ren, actor);
        if (!geometry->GetSource().empty()) throw std::runtime_error("Native vector profile does not admit a geometry shader");
        auto code = vertex->GetSource();
        if(this->GetNumberOfClippingPlanes()!=expected_clip_planes)
            throw std::runtime_error("Native vector clipping ownership changed during capture");
        if(expected_clip_planes && code.find("out float clipDistancesVSOutput[6]")==std::string::npos)
            throw std::runtime_error("Original native clipping distances are unavailable for capture");
        const auto main = code.find("void main");
        const auto end = code.rfind('}');
        if (main == std::string::npos || end == std::string::npos || end <= main)
            throw std::runtime_error("Original vertex shader has no bounded main");
        // Preserve the original homogeneous clip coordinates until the bounded
        // exporter validates and normalizes its private feedback buffer.
        std::string capture="\ngxVectorPosition = gl_Position;\n";
        std::string declarations="out vec4 gxVectorPosition;\n";
        if(expected_clip_planes) {
            declarations+="out vec3 gxVectorClipProof;\n";
            // Read the distances already produced by the original shader,
            // including its actual VBO shift/scale and float plane uniforms.
            // Inspect every distance before min: min alone can hide a NaN.
            capture+="gxVectorClipProof = vec3(0.0, 0.0, float(numClipPlanes));\n"
                "for (int gxPlane=0; gxPlane<numClipPlanes && gxPlane<6; ++gxPlane) {\n"
                "  float gxDistance=clipDistancesVSOutput[gxPlane];\n"
                "  if (isnan(gxDistance) || isinf(gxDistance)) gxVectorClipProof.y=1.0;\n"
                "  else gxVectorClipProof.x=min(gxVectorClipProof.x,gxDistance);\n"
                "}\n";
        }
        code.insert(end,capture);
        code.insert(main,declarations);
        vertex->SetSource(code);
        vtkNew<vtkTransformFeedback> feedback;
        feedback->AddVarying(vtkTransformFeedback::Vertex_ClipCoordinate_F, "gxVectorPosition");
        if (this->HaveCellScalars || this->ColorTextureMap)
            throw std::runtime_error("Native vector colour requires original point colours or uniform actor colour");
        if (this->Colors && code.find("out vec4 vertexColorVSOutput") == std::string::npos)
            throw std::runtime_error("Original mapped point colours have no capturable vertex output");
        if (code.find("out vec4 vertexColorVSOutput") != std::string::npos)
            feedback->AddVarying(vtkTransformFeedback::Color_RGBA_F, "vertexColorVSOutput");
        if(expected_clip_planes)
            feedback->AddVarying(vtkTransformFeedback::Normal_F,"gxVectorClipProof");
        auto* window = vtkOpenGLRenderWindow::SafeDownCast(ren->GetRenderWindow());
        auto* program = window->GetShaderCache()->ReadyShaderProgram(shaders, feedback);
        if (!program) throw std::runtime_error("Original capture shader did not compile");
        if (cell.Program != program) {cell.Program = program; cell.VAO->ReleaseGraphicsResources(); cell.VAO->Bind();}
        cell.ShaderSourceTime.Modified();
        this->SetCustomUniforms(cell, actor);
        this->SetMapperShaderParameters(cell, ren, actor);
        this->SetPropertyShaderParameters(cell, ren, actor);
        this->SetCameraShaderParameters(cell, ren, actor);
        this->SetLightingShaderParameters(cell, ren, actor);
        this->InvokeEvent(vtkCommand::UpdateShaderEvent, cell.Program);
    }
    void RenderPieceDraw(vtkRenderer* ren, vtkActor* actor) override {
        auto* helper = vtkOpenGLGL2PSHelper::GetInstance();
        if (!capture_pass) {
            this->Superclass::RenderPieceDraw(ren, actor); return;
        }
        const int count = this->VBOs->GetNumberOfTuples("vertexMC");
        const int representation = actor->GetProperty()->GetRepresentation();
        helper->SetPointSize(actor->GetProperty()->GetPointSize());
        helper->SetLineWidth(actor->GetProperty()->GetLineWidth());
        double depth_range[2]; glGetDoublev(GL_DEPTH_RANGE, depth_range);
        if (!std::isfinite(depth_range[0]) || !std::isfinite(depth_range[1]) ||
            depth_range[0]<0 || depth_range[0]>1 || depth_range[1]<0 || depth_range[1]>1)
            throw std::runtime_error("Native vector capture received an invalid device depth range");
        for (int kind = PrimitiveStart; kind <= PrimitiveTriStrips; ++kind) {
            auto& cell = this->Primitives[kind];
            if (!cell.IBO->IndexCount) continue;
            if (cell.IBO->IndexCount > 2000000 || captured_vertices > 2000000 - cell.IBO->IndexCount)
                throw std::runtime_error("Native vector feedback exceeds its bounded vertex budget");
            this->DrawingVertices = false; this->DrawingSelection = false;
            this->UpdateShaders(cell, ren, actor);
            auto* feedback = cell.Program->GetTransformFeedback();
            const auto mode = this->GetOpenGLMode(representation, kind);
            feedback->SetNumberOfVertices(mode, cell.IBO->IndexCount);
            active_feedback = feedback;
            feedback->BindBuffer();
            cell.IBO->Bind();
            glDrawRangeElements(mode, 0, static_cast<GLuint>(count - 1),
                static_cast<GLsizei>(cell.IBO->IndexCount), GL_UNSIGNED_INT, nullptr);
            cell.IBO->Release();
            feedback->ReadBuffer();
            feedback->ReleaseGraphicsResources();
            active_feedback = nullptr;
            struct feedback_bytes_scope {
                vtkTransformFeedback* value;
                ~feedback_bytes_scope() noexcept {try {value->ReleaseBufferData();} catch (...) {}}
            } held_feedback_bytes{feedback};
            if (!feedback->GetBufferData()) throw std::runtime_error("Original GPU returned no vector feedback");
            const size_t stride = feedback->GetBytesPerVertex() / sizeof(float);
            auto* vertices = static_cast<float*>(feedback->GetBufferData());
            const auto& varyings=feedback->GetVaryings();
            const size_t geometry_stride=expected_clip_planes?stride-3:stride;
            if(expected_clip_planes &&
               (varyings.empty() || varyings.back().Role!=vtkTransformFeedback::Normal_F ||
                varyings.back().Identifier!="gxVectorClipProof" || (geometry_stride!=4 && geometry_stride!=8) ||
                varyings.size()!=(geometry_stride==4?2u:3u) ||
                varyings.front().Role!=vtkTransformFeedback::Vertex_ClipCoordinate_F ||
                (geometry_stride==8 && varyings[1].Role!=vtkTransformFeedback::Color_RGBA_F))) {
                feedback->ReleaseBufferData();
                throw std::runtime_error("Native clipping proof has an invalid feedback layout");
            }
            gx3de_vector_footprint actual_footprint;
            int width=0,height=0,left=0,bottom=0;
            if(navigation_footprint.present) {
                // Use the original GL2PS helper's actual viewport truncation
                // and float operations, not a different projection estimate.
                double viewport[4];ren->GetViewport(viewport);
                const int* size=ren->GetRenderWindow()->GetSize();
                left=static_cast<int>(viewport[0]*size[0]);
                bottom=static_cast<int>(viewport[1]*size[1]);
                width=static_cast<int>(viewport[2]*size[0])-left;
                height=static_cast<int>(viewport[3]*size[1])-bottom;
                if(width<=0 || height<=0) {
                    feedback->ReleaseBufferData();
                    throw std::runtime_error("Native vector viewport has no bounded device footprint");
                }
            }
            for (size_t i = 0; i < feedback->GetNumberOfVertices(); ++i) {
                auto* vertex = vertices + i * stride;
                if(expected_clip_planes) {
                    const float* proof=vertex+geometry_stride;
                    if(!std::isfinite(proof[0]) || !std::isfinite(proof[1]) || !std::isfinite(proof[2]) ||
                       proof[0]<0.f || proof[1]!=0.f || proof[2]!=float(expected_clip_planes)) {
                        feedback->ReleaseBufferData();
                        throw std::runtime_error("Original native clipping is active or uncertain during vector capture");
                    }
                }
                if (!std::isfinite(vertex[3]) || vertex[3] <= 0) {
                    feedback->ReleaseBufferData();
                    throw std::runtime_error("Native vector vertex crosses the camera eye plane");
                }
                for (int axis = 0; axis < 3; ++axis) {
                    const double value = double(vertex[axis]) / vertex[3];
                    if (!std::isfinite(value) || std::abs(value) > 1.000008) {
                        feedback->ReleaseBufferData();
                        throw std::runtime_error("Native vector capture requires unimplemented frustum clipping");
                    }
                }
                for (int axis = 0; axis < 3; ++axis) vertex[axis] /= vertex[3];
                if(navigation_footprint.present) {
                    const float half_width=width*.5f,half_height=height*.5f;
                    actual_footprint.add(half_width*vertex[0]+(left+half_width),
                                         half_height*vertex[1]+(bottom+half_height));
                }
                // Original stock GL2PS text uses window depth. Its feedback
                // helper maps X/Y but omits this NDC-to-window Z conversion.
                // Normalize only the private export buffer, never gl_Position.
                vertex[2] = static_cast<float>(depth_range[0] +
                    (double(vertex[2])+1.)*.5*(depth_range[1]-depth_range[0]));
                vertex[3] = 1.0f;
            }
            // Recheck the actual original GPU coordinates before emitting any
            // primitive. An uncertain CPU preflight cannot commit an export
            // whose scientific geometry would cover the raster navigation cube.
            if(navigation_footprint.present &&
               !actual_footprint.separated(navigation_footprint,footprint_margin)) {
                feedback->ReleaseBufferData();
                throw std::runtime_error("Native vector geometry overlaps its navigation annotation");
            }
            if(expected_clip_planes) {
                vtkNew<gx3de_vector_feedback_view> view;
                view->SetNumberOfVertices(feedback->GetNumberOfVertices());
                view->SetPrimitiveMode(feedback->GetPrimitiveMode());
                for(size_t index=0;index+1<varyings.size();++index)
                    view->AddVarying(varyings[index].Role,varyings[index].Identifier);
                if(feedback->GetNumberOfVertices()>2000000 ||
                   feedback->GetNumberOfVertices()>std::numeric_limits<size_t>::max()/geometry_stride) {
                    feedback->ReleaseBufferData();
                    throw std::runtime_error("Native clipping proof exceeds its geometry transfer budget");
                }
                view->vertices.resize(feedback->GetNumberOfVertices()*geometry_stride);
                for(size_t index=0;index<feedback->GetNumberOfVertices();++index)
                    std::copy_n(vertices+index*stride,geometry_stride,view->vertices.data()+index*geometry_stride);
                if(view->vertices.size()*sizeof(float)!=view->GetBufferSize()) {
                    feedback->ReleaseBufferData();
                    throw std::runtime_error("Native clipping proof geometry view is inconsistent");
                }
                helper->ProcessTransformFeedback(view,ren,actor);
            } else {
                helper->ProcessTransformFeedback(feedback, ren, actor);
            }
            captured_vertices += feedback->GetNumberOfVertices();
            feedback->ReleaseBufferData();
            if (kind < 3) this->PrimitiveIDOffset = this->CellCellMap->GetPrimitiveOffsets()[kind + 1];
        }
    }
};
vtkStandardNewMacro(gx3de_vector_export_mapper);

// The original target remains authoritative; only mapper instances are held
// temporarily during export. No camera, visibility, Scene or data is changed.
struct gx3de_vector_export_scope {
    struct item {
        vtkSmartPointer<vtkActor> actor;
        vtkSmartPointer<vtkPolyDataMapper> original;
        vtkSmartPointer<gx3de_vector_export_mapper> capture;
    };
    std::vector<item> items;
    std::string unsupported;
    bool installed = false;
    explicit gx3de_vector_export_scope(gx3de_target* target,bool backend_ready) {
        if (!backend_ready) {unsupported="unqualified_native_pdf_backend";return;}
        if (target->rendered.size() != 1) {unsupported="multiple_viewports";return;}
        auto& viewport=target->rendered.front();
        if (!viewport.volumes.empty() || !viewport.texture_actors.empty()) {unsupported="volume_or_texture";return;}
        if (viewport.orientation_renderer) {unsupported="overlapping_navigation_annotation";return;}
        auto* renderer=viewport.renderer.GetPointer();
        gx3de_vector_footprint navigation;
        if(viewport.navcube_renderer) {
            // The original cube owns only 26 plain 3D box actors. Its renderer
            // clips them to this device viewport; keep an extra four pixels
            // around its edges for raster sampling. Unknown annotation owners
            // retain the complete native-frame fallback.
            auto* cube=viewport.navcube_renderer.GetPointer();
            auto* props=cube->GetViewProps();
            if(viewport.navcube_actors.size()!=26 || props->GetNumberOfItems()!=26) {
                unsupported="overlapping_navigation_annotation";return;
            }
            for(const auto& actor:viewport.navcube_actors)
                if(!props->IsItemPresent(actor) || actor->GetProperty()->GetLineWidth()!=1. ||
                   actor->GetProperty()->GetRenderLinesAsTubes() || actor->GetTexture()) {
                    unsupported="overlapping_navigation_annotation";return;
                }
            int width=0,height=0,left=0,bottom=0;
            cube->GetTiledSizeAndOrigin(&width,&height,&left,&bottom);
            if(width<=0 || height<=0 || left<0 || bottom<0 ||
               int64_t(left)+width>target->width || int64_t(bottom)+height>target->height) {
                unsupported="overlapping_navigation_annotation";return;
            }
            navigation.add(double(left)-4.,double(bottom)-4.);
            navigation.add(double(left)+width+4.,double(bottom)+height+4.);
        }
        int device_width=0,device_height=0,device_left=0,device_bottom=0;
        if(navigation.present) {
            renderer->GetTiledSizeAndOrigin(&device_width,&device_height,&device_left,&device_bottom);
            if(device_width<=0 || device_height<=0) {unsupported="overlapping_navigation_annotation";return;}
        }
        auto* actors=renderer->GetActors();actors->InitTraversal();
        size_t total=0;std::unordered_set<vtkActor*> seen;
        while (auto* actor=actors->GetNextActor()) {
            if (!actor->GetVisibility()) continue;
            auto* mapper=vtkPolyDataMapper::SafeDownCast(actor->GetMapper());
            auto* property=actor->GetProperty();
            if (!mapper || !vtkOpenGLPolyDataMapper::SafeDownCast(mapper)) {unsupported="unsupported_visible_mapper";return;}
            if (actor->GetTexture() || property->GetOpacity()!=1 || actor->GetForceTranslucent()) {unsupported="texture_or_transparency";return;}
            if (property->GetBackfaceCulling() || property->GetFrontfaceCulling() || property->GetEdgeVisibility() ||
                property->GetRenderPointsAsSpheres() || property->GetRenderLinesAsTubes()) {unsupported="unsupported_fragment_or_edge_effect";return;}
            auto* shader=actor->GetShaderProperty();
            if (shader->HasVertexShaderCode() || shader->HasGeometryShaderCode() || shader->HasFragmentShaderCode() || shader->GetNumberOfShaderReplacements()) {unsupported="custom_shader";return;}
            const int clip_count=mapper->GetNumberOfClippingPlanes();
            if(clip_count<0 || clip_count>6) {unsupported="mapper_clipping";return;}
            mapper->Update();auto* poly=mapper->GetInput();
            if (!poly || poly->GetNumberOfPoints()>500000) {unsupported="input_vertex_budget";return;}
            if(clip_count) {
                vtkNew<vtkMatrix4x4> actor_matrix;
                actor->GetModelToWorldMatrix(actor_matrix);
                for(int plane=0;plane<clip_count;++plane) {
                    double equation[4];mapper->GetClippingPlaneInDataCoords(actor_matrix,plane,equation);
                    for(double value:equation)
                        if(!std::isfinite(value)) {unsupported="mapper_clipping";return;}
                    for(vtkIdType point_index=0;point_index<poly->GetNumberOfPoints();++point_index) {
                        double point[3];poly->GetPoint(point_index,point);
                        double distance=equation[3],magnitude=std::abs(equation[3]);
                        for(int axis=0;axis<3;++axis) {
                            const double term=equation[axis]*point[axis];
                            distance+=term;magnitude+=std::abs(term);
                        }
                        // Admission needs a strictly positive margin above
                        // arithmetic uncertainty. Boundary contact, negative
                        // or unbounded values retain the full native frame.
                        const double bound=64.*std::numeric_limits<double>::epsilon()*std::max(1.,magnitude);
                        if(!std::isfinite(distance) || !std::isfinite(magnitude) || distance<=bound) {
                            unsupported="mapper_clipping";return;
                        }
                    }
                }
            }
            size_t bound=0;
            for (auto* cells : {poly->GetVerts(),poly->GetLines(),poly->GetPolys(),poly->GetStrips()}) {
                const size_t ids=static_cast<size_t>(cells->GetNumberOfConnectivityIds());
                if (ids>666666 || bound>2000000-3*ids) {unsupported="feedback_vertex_budget";return;}
                bound+=3*ids;
            }
            if (total>2000000-bound) {unsupported="feedback_vertex_budget";return;}total+=bound;
            int cell_flag=0;auto* colours=mapper->MapScalars(1.0,cell_flag);
            if (mapper->GetInterpolateScalarsBeforeMapping() || mapper->GetColorCoordinates() || (colours && cell_flag)) {unsupported="texture_or_cell_scalar_colour";return;}
            if (colours) {
                if (colours->GetNumberOfTuples()!=poly->GetNumberOfPoints() || colours->GetNumberOfComponents()!=4) {unsupported="point_colour_shape";return;}
                bool varying_colour=false;
                for (vtkIdType i=0;i<colours->GetNumberOfTuples();++i) {
                    if (colours->GetComponent(i,3)!=255) {unsupported="point_colour_transparency";return;}
                    for(int component=0;component<3;++component)
                        if(colours->GetComponent(i,component)!=colours->GetComponent(0,component))varying_colour=true;
                }
                const bool interpolation=property->GetRepresentation()!=VTK_POINTS &&
                    (poly->GetNumberOfLines() || poly->GetNumberOfPolys() || poly->GetNumberOfStrips());
                // PDF triangle meshes interpolate in device space. Preserve
                // the original GPU's perspective-correct colours as a complete
                // raster frame when those mathematical meanings differ.
                if(varying_colour && interpolation && !renderer->GetActiveCamera()->GetParallelProjection()) {
                    unsupported="perspective_interpolated_colour";return;
                }
            }
            vtkNew<vtkMatrix4x4> matrix;
            vtkMatrix4x4::Multiply4x4(renderer->GetActiveCamera()->GetCompositeProjectionTransformMatrix(renderer->GetTiledAspectRatio(),-1,1),actor->GetMatrix(),matrix);
            gx3de_vector_footprint footprint;
            for(vtkIdType i=0;i<poly->GetNumberOfPoints();++i) {
                double point[4]={0,0,0,1},clip[4];poly->GetPoint(i,point);matrix->MultiplyPoint(point,clip);
                if(!std::isfinite(clip[3]) || clip[3]<=0) {unsupported="camera_eye_clipping";return;}
                for(int axis=0;axis<3;++axis)
                    if(!std::isfinite(clip[axis]) || std::abs(clip[axis]/clip[3])>1.0) {unsupported="frustum_clipping";return;}
                if(navigation.present)
                    footprint.add(device_left+(clip[0]/clip[3]+1.)*.5*device_width,
                                  device_bottom+(clip[1]/clip[3]+1.)*.5*device_height);
            }
            // The original PDF writer can join adjacent lines with miters.
            // PDF's default miter limit bounds miter length/line width by 10;
            // keep that entire length, a full point width and four sampling
            // pixels. The owned helper's width/size factors are exactly one.
            const double footprint_margin=4.+std::max(10.*double(property->GetLineWidth()),
                                                       double(property->GetPointSize()));
            if(navigation.present && !footprint.separated(navigation,footprint_margin)) {
                unsupported="overlapping_navigation_annotation";return;
            }
            auto capture=vtkSmartPointer<gx3de_vector_export_mapper>::New();
            capture->ShallowCopy(mapper);
            capture->SetClippingPlanes(mapper->GetClippingPlanes());
            capture->expected_clip_planes=clip_count;
            if (mapper->GetInputConnection(0,0)) capture->SetInputConnection(mapper->GetInputConnection(0,0));
            else capture->SetInputData(poly);
            capture->expected_camera=renderer->GetActiveCamera();
            capture->navigation_footprint=navigation;
            capture->footprint_margin=footprint_margin;
            items.push_back({actor,mapper,capture});seen.insert(actor);
        }
        for(const auto& prop:viewport.props)
            if(prop.actor->GetVisibility() && !seen.count(prop.actor)) {unsupported="unaccounted_scientific_prop";return;}
        if(items.empty()) {unsupported="no_visible_model_geometry";return;}
    }
    void install() {installed=true;for(auto& row:items)row.actor->SetMapper(row.capture);}
    size_t vertices() const {size_t count=0;for(const auto& row:items)count+=row.capture->captured_vertices;return count;}
    std::string failure() const {
        for(const auto& row:items) {
            if(!row.capture->failure.empty())return row.capture->failure;
            if(!row.capture->captured_vertices)return "Supported visible model actor emitted no vector geometry";
        }
        return {};
    }
    ~gx3de_vector_export_scope() {if(installed)for(auto& row:items)row.actor->SetMapper(row.original);}
};
struct gx3de_vector_staged_file {
    std::filesystem::path path;
    explicit gx3de_vector_staged_file(const std::string& value):path(value){}
    ~gx3de_vector_staged_file() noexcept {
        try {std::error_code ignored;std::filesystem::remove(path,ignored);}
        catch (...) { /* Cleanup never replaces the original export outcome. */ }
    }
};
static std::string gx3de_vector_sha(const void* bytes,size_t count) {
    unsigned char digest[EVP_MAX_MD_SIZE];unsigned int length=0;
    if(EVP_Digest(bytes,count,digest,&length,EVP_sha256(),nullptr)!=1 || length!=32)throw std::runtime_error("Native export digest failed");
    static constexpr char digits[]="0123456789abcdef";std::string result;
    for(unsigned int i=0;i<length;++i){result+=digits[digest[i]>>4];result+=digits[digest[i]&15];}return result;
}
static std::string gx3de_vector_file_sha(const std::string& path) {
    std::ifstream stream(path,std::ios::binary);if(!stream)throw std::runtime_error("Native export cannot verify its staged artifact");
    EVP_MD_CTX* raw=EVP_MD_CTX_new();if(!raw)throw std::bad_alloc();
    std::unique_ptr<EVP_MD_CTX,decltype(&EVP_MD_CTX_free)> context(raw,EVP_MD_CTX_free);
    if(EVP_DigestInit_ex(raw,EVP_sha256(),nullptr)!=1)throw std::runtime_error("Native export digest initialization failed");
    std::array<char,65536> block;
    while(stream){stream.read(block.data(),block.size());if(stream.gcount()>0 && EVP_DigestUpdate(raw,block.data(),size_t(stream.gcount()))!=1)throw std::runtime_error("Native export digest update failed");}
    if(!stream.eof())throw std::runtime_error("Native export artifact read failed");
    unsigned char digest[32];unsigned int length=0;if(EVP_DigestFinal_ex(raw,digest,&length)!=1 || length!=32)throw std::runtime_error("Native export digest finalization failed");
    static constexpr char digits[]="0123456789abcdef";std::string result;
    for(unsigned int i=0;i<length;++i){result+=digits[digest[i]>>4];result+=digits[digest[i]&15];}return result;
}
static bool gx3de_pdf_raster_context_ready() noexcept {
    const std::array<void*,4> functions={{reinterpret_cast<void*>(&gl2psBeginPage),
        reinterpret_cast<void*>(&gl2psForceRasterPos),reinterpret_cast<void*>(&gl2psDrawPixels),
        reinterpret_cast<void*>(&gl2psEndPage)}};
#if defined(__unix__) || defined(__APPLE__)
    Dl_info owner{};
    if (!dladdr(functions[0],&owner) || !owner.dli_fbase) return false;
    for (auto* function:functions) {
        Dl_info actual{};
        if (!dladdr(function,&actual) || actual.dli_fbase!=owner.dli_fbase) return false;
    }
    return true;
#elif defined(_WIN32)
    HMODULE owner=nullptr;
    constexpr DWORD flags=GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT;
    if(!GetModuleHandleExA(flags,reinterpret_cast<LPCSTR>(functions[0]),&owner))return false;
    for(auto* function:functions) {
        HMODULE actual=nullptr;
        if(!GetModuleHandleExA(flags,reinterpret_cast<LPCSTR>(function),&actual) || actual!=owner)return false;
    }
    return true;
#else
    return false;
#endif
}
static bool gx3de_pdf_rgba_backend_ready() noexcept {
#if defined(__linux__)
    try {
        if (std::strlen(GX3DE_PRIVATE_GL2PS_SHA256)!=64) return false;
        struct symbol {const char* name;void* address;};
#define GX3DE_GL2PS_BINDING(name) {#name,reinterpret_cast<void*>(&name)}
        // The complete existing ABI covers stateful original helper calls as
        // well as manually injected primitives, not just the page endpoints.
        const std::array<symbol,28> functions={{
            GX3DE_GL2PS_BINDING(gl2psAddPolyPrimitive), GX3DE_GL2PS_BINDING(gl2psBeginPage),
            GX3DE_GL2PS_BINDING(gl2psBeginViewport), GX3DE_GL2PS_BINDING(gl2psBlendFunc),
            GX3DE_GL2PS_BINDING(gl2psDisable), GX3DE_GL2PS_BINDING(gl2psDrawImageMap),
            GX3DE_GL2PS_BINDING(gl2psDrawPixels), GX3DE_GL2PS_BINDING(gl2psEnable),
            GX3DE_GL2PS_BINDING(gl2psEndPage), GX3DE_GL2PS_BINDING(gl2psEndViewport),
            GX3DE_GL2PS_BINDING(gl2psForceRasterPos), GX3DE_GL2PS_BINDING(gl2psGetFileExtension),
            GX3DE_GL2PS_BINDING(gl2psGetFileFormat), GX3DE_GL2PS_BINDING(gl2psGetFormatDescription),
            GX3DE_GL2PS_BINDING(gl2psGetOptions), GX3DE_GL2PS_BINDING(gl2psLineCap),
            GX3DE_GL2PS_BINDING(gl2psLineJoin), GX3DE_GL2PS_BINDING(gl2psLineWidth),
            GX3DE_GL2PS_BINDING(gl2psPointSize), GX3DE_GL2PS_BINDING(gl2psSetOptions),
            GX3DE_GL2PS_BINDING(gl2psSetTexScaling), GX3DE_GL2PS_BINDING(gl2psSorting),
            GX3DE_GL2PS_BINDING(gl2psSpecial), GX3DE_GL2PS_BINDING(gl2psSpecialColor),
            GX3DE_GL2PS_BINDING(gl2psText), GX3DE_GL2PS_BINDING(gl2psTextOpt),
            GX3DE_GL2PS_BINDING(gl2psTextOptColor), GX3DE_GL2PS_BINDING(gl2psTextOptColorBL)}};
#undef GX3DE_GL2PS_BINDING
        Dl_info owner{};
        if (!dladdr(functions[0].address,&owner) || !owner.dli_fbase || !owner.dli_fname) return false;
        for (const auto& function:functions) {
            Dl_info actual{};
            if (!dladdr(function.address,&actual) || actual.dli_fbase!=owner.dli_fbase) return false;
        }
        if (std::filesystem::file_size(owner.dli_fname)>33554432 ||
            gx3de_vector_file_sha(owner.dli_fname)!=GX3DE_PRIVATE_GL2PS_SHA256) return false;
        struct held_module {
            void* value;
            explicit held_module(const char* path):value(dlopen(path,RTLD_LAZY|RTLD_NOLOAD)){}
            ~held_module() noexcept {if(value)dlclose(value);}
        } dependency(owner.dli_fname);
        if (!dependency.value) return false;
        auto* marker=dlsym(dependency.value,"gl2psGXTXTNoContextPDFRGBA");
        Dl_info witness{};
        if (!marker || !dladdr(marker,&witness) || witness.dli_fbase!=owner.dli_fbase ||
            reinterpret_cast<GLint(*)()>(marker)()!=1) return false;
        // Lookup through both already-loaded original VTK dependency scopes;
        // a second GL2PS copy would split native and helper page ownership.
        for(auto* entry:{reinterpret_cast<void*>(&vtkOpenGLGL2PSHelperImpl::New),
                        reinterpret_cast<void*>(&vtkOpenGLGL2PSExporter::New)}) {
            Dl_info vtk_owner{};
            if (!dladdr(entry,&vtk_owner) || !vtk_owner.dli_fname) return false;
            held_module vtk_module(vtk_owner.dli_fname);
            if (!vtk_module.value) return false;
            for(const auto& function:functions)
                if(dlsym(vtk_module.value,function.name)!=function.address)return false;
        }
        return true;
    } catch (...) {return false;}
#else
    return false;
#endif
}
static std::string gx3de_vector_receipt(gx3de_target* target,const std::string& format,bool vector,
    size_t actors,size_t vertices,const std::string& reason,const std::string& output_sha,bool backend_ready=false) {
    // All strings are fixed native enum values or hexadecimal digests, never
    // caller-controlled paths, code, identifiers or interpolation authority.
    std::ostringstream json;
    json<<"{\"schema\":\"gxtxt.native3d.export_receipt.v1\",\"requested_format\":\""<<format
        <<"\",\"actual_class\":\""<<(vector?"hybrid":"raster_frame")<<"\",\"scientific_geometry\":\""<<(vector?"vector":"raster")
        <<"\",\"pure_vector\":false,\"model_actor_count\":"<<actors<<",\"captured_vertices\":"<<vertices
        <<",\"annotations\":\"original_raster_or_stock_vector\",\"all_visible_model_props_accounted\":"<<(vector?"true":"false")
        <<",\"colour_qualification\":\""<<(vector?"original_base_colours_without_fragment_lighting":"complete_native_frame")
        <<"\",\"fallback_reason\":\""<<reason<<"\",\"frame_width_px\":"<<target->width<<",\"frame_height_px\":"<<target->height
        <<",\"source_frame_sha256\":\""<<gx3de_vector_sha(target->rgba.data(),target->rgba.size())
        <<"\",\"output_sha256\":\""<<output_sha
        <<"\",\"native_pdf_backend_qualified\":"<<(backend_ready?"true":"false")
        <<",\"native_pdf_backend_sha256\":\""<<(backend_ready?GX3DE_PRIVATE_GL2PS_SHA256:"")<<"\"}";
    return json.str();
}
