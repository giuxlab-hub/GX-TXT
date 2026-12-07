#include "native_3d_engine_api_v1.h"
#include <math.h>
#include <stdio.h>
#include <string.h>
#define CHECK(call) do {gx3de_result rc=(call);if(rc!=GX3DE_OK){fprintf(stderr,"%s: %s\n",#call,gx3de_result_name(rc));return 1;}}while(0)
int main(void) {
    gx3de_info info={0};info.struct_size=sizeof(info);CHECK(gx3de_get_info(&info));
    if(info.abi_version!=1 || !(info.capabilities&GX3DE_CAP_BREP)){fprintf(stderr,"Native ABI/OCCT capability lost\n");return 1;}
    gx3de_engine *engine=NULL;gx3de_scene *scene=NULL;gx3de_view *view=NULL;gx3de_object *object=NULL;
    gx3de_vec3 points[]={{-1,-2,-3},{1,-2,-3},{0,2,3}};uint32_t triangles[]={0,1,2};
    CHECK(gx3de_engine_create(&engine));CHECK(gx3de_scene_create(engine,&scene));
    CHECK(gx3de_object_create_mesh(scene,points,3,triangles,1,&object));CHECK(gx3de_view_create(scene,&view));
    gx3de_camera camera={0};camera.struct_size=sizeof(camera);CHECK(gx3de_view_get_camera(view,&camera));camera.orthographic=1;CHECK(gx3de_view_set_camera(view,&camera));
    gx3de_bounds before={0},after={0};CHECK(gx3de_object_bounds(object,1,&before));
    CHECK(gx3de_view_orthographic_height_set(view,.25));CHECK(gx3de_view_camera_preset(view,GX3DE_CAMERA_FRONT,NULL));
    double orientationHeight=0,fitHeight=0,objectHeight=0;CHECK(gx3de_view_orthographic_height_get(view,&orientationHeight));
    if(orientationHeight!=.25){fprintf(stderr,"Orientation must retain magnification\n");return 1;}
    CHECK(gx3de_view_camera_preset(view,GX3DE_CAMERA_FIT_SCENE,NULL));CHECK(gx3de_view_orthographic_height_get(view,&fitHeight));
    CHECK(gx3de_view_orthographic_height_set(view,.125));CHECK(gx3de_view_camera_preset(view,GX3DE_CAMERA_FIT_OBJECT,object));CHECK(gx3de_view_orthographic_height_get(view,&objectHeight));
    CHECK(gx3de_object_bounds(object,1,&after));
    if(memcmp(&before,&after,sizeof(before))!=0){fprintf(stderr,"Fit changed geometry\n");return 1;}
    int correct=fitHeight>1 && fabs(fitHeight-objectHeight)<1e-12;
    printf("{\"orientation_height\":%.17g,\"fit_scene_height\":%.17g,\"fit_object_height\":%.17g,\"geometry_unchanged\":true,\"fit_replaces_old_zoom\":%s}\n",orientationHeight,fitHeight,objectHeight,correct?"true":"false");
    CHECK(gx3de_view_destroy(view));CHECK(gx3de_scene_destroy(scene));gx3de_engine_destroy(engine);return correct?0:2;
}
